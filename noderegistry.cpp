#include "noderegistry.h"

#include "datatyperegistry.h"

#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QSet>
#include <QStringList>

namespace {

QVariantList buildGroupedTypeTree(const QVariantList &types)
{
    bool hasExplicitGroup = false;
    for (const QVariant &typeValue : types) {
        if (!typeValue.canConvert<QVariantMap>()) {
            continue;
        }
        if (!typeValue.toMap().value("group").toString().trimmed().isEmpty()) {
            hasExplicitGroup = true;
            break;
        }
    }

    if (!hasExplicitGroup) {
        return {};
    }

    QStringList groupOrder;
    QHash<QString, QVariantList> groupedTypes;
    for (const QVariant &typeValue : types) {
        if (!typeValue.canConvert<QVariantMap>()) {
            continue;
        }

        QVariantMap typeMap = typeValue.toMap();
        QString groupName = typeMap.value("group").toString().trimmed();
        if (groupName.isEmpty()) {
            groupName = QStringLiteral("Other");
        }

        if (!groupedTypes.contains(groupName)) {
            groupOrder.append(groupName);
            groupedTypes.insert(groupName, {});
        }

        QVariantList groupTypes = groupedTypes.value(groupName);
        groupTypes.append(typeMap);
        groupedTypes.insert(groupName, groupTypes);
    }

    QVariantList groups;
    for (const QString &groupName : groupOrder) {
        QVariantMap group;
        group["group"] = groupName;
        group["types"] = groupedTypes.value(groupName);
        groups.append(group);
    }
    return groups;
}

QVariantList sourceTaggedTypes(const QJsonArray &types, const NodeSchemaSource &source)
{
    QVariantList result;
    for (const QJsonValue &typeValue : types) {
        if (!typeValue.isObject()) {
            continue;
        }
        QVariantMap typeMap = typeValue.toObject().toVariantMap();
        typeMap["source"] = source.toVariantMap();
        result.append(typeMap);
    }
    return result;
}

QString displayPath(const QString &path)
{
    if (path.startsWith(QStringLiteral(":/"))) {
        return path;
    }
    return QDir::toNativeSeparators(path);
}

} // namespace

QVariantMap NodeSchemaSource::toVariantMap() const
{
    QVariantMap map;
    map["id"] = id;
    map["title"] = title;
    map["version"] = version;
    map["rootPath"] = rootPath;
    map["manifestPath"] = manifestPath;
    map["builtIn"] = builtIn;
    return map;
}

QVariantMap NodeSchema::toVariantMap() const
{
    QVariantMap map = raw;
    map["id"] = id;
    map["title"] = title;
    map["category"] = category;
    map["source"] = source.toVariantMap();
    map["inputs"] = inputs;
    map["outputs"] = outputs;
    map["params"] = params;
    map["runtime"] = runtime;
    return map;
}

NodeSchema NodeSchema::fromVariantMap(const QVariantMap &map, const QString &category, const NodeSchemaSource &source)
{
    NodeSchema schema;
    schema.raw = map;
    schema.id = map.value("id").toString();
    schema.title = map.value("title").toString();
    if (schema.title.isEmpty()) {
        schema.title = schema.id;
    }
    schema.category = category;
    schema.source = source;
    schema.inputs = map.value("inputs").toList();
    schema.outputs = map.value("outputs").toList();
    schema.params = map.value("params").toList();
    schema.runtime = map.value("runtime").toMap();
    return schema;
}

QString NodeSchemaIssue::severityName() const
{
    return severity == Warning ? QStringLiteral("warning") : QStringLiteral("error");
}

QVariantMap NodeSchemaIssue::toVariantMap() const
{
    QVariantMap map;
    map["severity"] = severityName();
    map["code"] = code;
    map["nodeType"] = nodeType;
    map["location"] = location;
    map["message"] = message;
    return map;
}

NodeSchemaRegistry::NodeSchemaRegistry(QObject *parent)
    : QObject(parent)
{
    loadSources();
}

QVariantList NodeSchemaRegistry::getNodeTypes() const
{
    return m_nodeTypeTree;
}

QVariantMap NodeSchemaRegistry::getNodeDefinition(const QString &typeId) const
{
    return getNodeSchema(typeId);
}

QVariantMap NodeSchemaRegistry::getNodeSchema(const QString &typeId) const
{
    if (!m_schemas.contains(typeId)) {
        return {};
    }
    return m_schemas.value(typeId).toVariantMap();
}

QVariantList NodeSchemaRegistry::getSchemaIssues() const
{
    QVariantList issues;
    for (const NodeSchemaIssue &issue : m_issues) {
        issues.append(issue.toVariantMap());
    }
    return issues;
}

QVariantList NodeSchemaRegistry::getSchemaSources() const
{
    QVariantList sources;
    for (const NodeSchemaSource &source : m_sources) {
        sources.append(source.toVariantMap());
    }
    return sources;
}

QVariantList NodeSchemaRegistry::getPlugins() const
{
    return m_pluginRegistry.getPlugins();
}

QVariantList NodeSchemaRegistry::getPluginIssues() const
{
    return m_pluginRegistry.getIssues();
}

bool NodeSchemaRegistry::hasSchemaErrors() const
{
    for (const NodeSchemaIssue &issue : m_issues) {
        if (issue.isError()) {
            return true;
        }
    }
    return false;
}

bool NodeSchemaRegistry::hasNodeDefinition(const QString &typeId) const
{
    return hasNodeSchema(typeId);
}

bool NodeSchemaRegistry::hasNodeSchema(const QString &typeId) const
{
    return m_schemas.contains(typeId);
}

NodeSchema NodeSchemaRegistry::nodeSchema(const QString &typeId) const
{
    return m_schemas.value(typeId);
}

void NodeSchemaRegistry::loadSources()
{
    m_nodeTypeTree.clear();
    m_schemas.clear();
    m_sources.clear();
    m_issues.clear();

    m_pluginRegistry.reload();
    loadBuiltInSources();
    loadPluginSources();
    validateLoadedSchemas();

    qDebug() << "NodeSchemaRegistry: loaded node schemas:" << m_schemas.size();
    if (!m_issues.isEmpty()) {
        qWarning() << "NodeSchemaRegistry: schema issues:" << m_issues.size();
        for (const NodeSchemaIssue &issue : m_issues) {
            qWarning().noquote() << QString("[%1] %2 %3: %4")
                                        .arg(issue.severityName(), issue.nodeType, issue.location, issue.message);
        }
    }
}

void NodeSchemaRegistry::loadBuiltInSources()
{
    NodeSchemaSource source;
    source.id = QStringLiteral("core");
    source.title = QStringLiteral("Core");
    source.version = QStringLiteral("0.1.0");
    source.rootPath = QStringLiteral(":/config");
    source.builtIn = true;
    m_sources.append(source);

    loadJsonSource(QStringLiteral(":/config/nodes_config.json"), source);
}

void NodeSchemaRegistry::loadPluginSources()
{
    for (const PluginRegistryIssue &issue : m_pluginRegistry.issues()) {
        appendIssue(issue.isError() ? NodeSchemaIssue::Error : NodeSchemaIssue::Warning,
                    issue.code,
                    issue.pluginId,
                    issue.location,
                    issue.message);
    }

    for (const PluginManifest &plugin : m_pluginRegistry.enabledPlugins()) {
        NodeSchemaSource source;
        source.id = plugin.id;
        source.title = plugin.name;
        source.version = plugin.version;
        source.manifestPath = plugin.manifestPath;
        source.rootPath = plugin.rootPath;
        source.builtIn = false;

        m_sources.append(source);
        for (const QString &nodeFile : plugin.nodeFiles) {
            const QString nodeConfigPath = QDir(source.rootPath).filePath(nodeFile);
            loadJsonSource(QFileInfo(nodeConfigPath).absoluteFilePath(), source);
        }
    }
}

void NodeSchemaRegistry::loadJsonSource(const QString &path, const NodeSchemaSource &source)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        appendIssue(NodeSchemaIssue::Error,
                    "config_open_failed",
                    {},
                    displayPath(path),
                    QString("Failed to open node config: %1").arg(displayPath(path)));
        return;
    }

    QJsonParseError parseError;
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll(), &parseError);
    if (parseError.error != QJsonParseError::NoError) {
        appendIssue(NodeSchemaIssue::Error,
                    "config_parse_failed",
                    {},
                    displayPath(path),
                    QString("Failed to parse node config: %1").arg(parseError.errorString()));
        return;
    }

    if (!doc.isArray()) {
        appendIssue(NodeSchemaIssue::Error,
                    "config_root_not_array",
                    {},
                    displayPath(path),
                    QString("Node config must be a JSON array: %1").arg(displayPath(path)));
        return;
    }

    const QJsonArray categoryArray = doc.array();

    for (int categoryIndex = 0; categoryIndex < categoryArray.size(); ++categoryIndex) {
        const QJsonValue categoryValue = categoryArray[categoryIndex];
        if (!categoryValue.isObject()) {
            appendIssue(NodeSchemaIssue::Error,
                        "category_not_object",
                        {},
                        QString("categories[%1]").arg(categoryIndex),
                        "Node category entry must be an object.");
            continue;
        }

        const QJsonObject categoryObject = categoryValue.toObject();
        const QString category = categoryObject.value("category").toString();
        if (category.isEmpty()) {
            appendIssue(NodeSchemaIssue::Warning,
                        "empty_category_name",
                        {},
                        QString("categories[%1].category").arg(categoryIndex),
                        "Node category has no display name.");
        }

        if (!categoryObject.value("types").isArray()) {
            appendIssue(NodeSchemaIssue::Error,
                        "category_types_not_array",
                        {},
                        QString("categories[%1].types").arg(categoryIndex),
                        "Node category types must be an array.");
            continue;
        }

        const QJsonArray types = categoryObject.value("types").toArray();
        QVariantMap categoryView = categoryObject.toVariantMap();
        categoryView["source"] = source.toVariantMap();
        const QVariantList typesView = sourceTaggedTypes(types, source);
        categoryView["types"] = typesView;

        const QVariantList groupedTypes = buildGroupedTypeTree(typesView);
        if (!groupedTypes.isEmpty()) {
            categoryView["groups"] = groupedTypes;
        }
        m_nodeTypeTree.append(categoryView);

        for (int typeIndex = 0; typeIndex < types.size(); ++typeIndex) {
            const QJsonValue typeValue = types[typeIndex];
            if (!typeValue.isObject()) {
                appendIssue(NodeSchemaIssue::Error,
                            "node_schema_not_object",
                            {},
                            QString("categories[%1].types[%2]").arg(categoryIndex).arg(typeIndex),
                            "Node schema entry must be an object.");
                continue;
            }

            const QVariantMap typeMap = typeValue.toObject().toVariantMap();
            const NodeSchema schema = NodeSchema::fromVariantMap(typeMap, category, source);
            registerSchema(schema);
        }
    }
}

void NodeSchemaRegistry::registerSchema(const NodeSchema &schema)
{
    if (schema.id.isEmpty()) {
        appendIssue(NodeSchemaIssue::Error,
                    "empty_node_type",
                    {},
                    schema.category,
                    "Node schema has no id.");
        return;
    }

    if (m_schemas.contains(schema.id)) {
        const NodeSchema existingSchema = m_schemas.value(schema.id);
        appendIssue(NodeSchemaIssue::Error,
                    "duplicate_node_type",
                    schema.id,
                    "id",
                    QString("Duplicate node schema ignored: %1 from %2. Already provided by %3.")
                        .arg(schema.id,
                             schema.source.title.isEmpty() ? schema.source.id : schema.source.title,
                             existingSchema.source.title.isEmpty() ? existingSchema.source.id : existingSchema.source.title));
        return;
    }

    m_schemas.insert(schema.id, schema);
}

void NodeSchemaRegistry::validateLoadedSchemas()
{
    for (auto it = m_schemas.cbegin(); it != m_schemas.cend(); ++it) {
        validateSchema(it.value());
    }
}

void NodeSchemaRegistry::validateSchema(const NodeSchema &schema)
{
    if (schema.title.isEmpty()) {
        appendIssue(NodeSchemaIssue::Warning,
                    "empty_node_title",
                    schema.id,
                    "title",
                    "Node schema has no display title.");
    }

    if (schema.category.isEmpty()) {
        appendIssue(NodeSchemaIssue::Warning,
                    "empty_node_category",
                    schema.id,
                    "category",
                    "Node schema has no category.");
    }

    const QString backend = schema.runtime.value("backend").toString();
    const QString executor = schema.runtime.value("executor").toString();
    if (backend.isEmpty()) {
        appendIssue(NodeSchemaIssue::Warning,
                    "missing_runtime_backend",
                    schema.id,
                    "runtime.backend",
                    "Node schema has no runtime backend; local_cpp will be assumed at execution time.");
    }

    if ((backend.isEmpty() || backend == "local_cpp") && executor.isEmpty()) {
        appendIssue(NodeSchemaIssue::Error,
                    "missing_runtime_executor",
                    schema.id,
                    "runtime.executor",
                    "local_cpp node schema must declare a runtime executor.");
    }

    if (schema.runtime.value("terminal").toBool() && !schema.outputs.isEmpty()) {
        appendIssue(NodeSchemaIssue::Warning,
                    "terminal_has_outputs",
                    schema.id,
                    "outputs",
                    "Terminal node schema should normally not declare output ports.");
    }

    validatePorts(schema, "inputs", schema.inputs);
    validatePorts(schema, "outputs", schema.outputs);
    validateParams(schema);
}

void NodeSchemaRegistry::validatePorts(const NodeSchema &schema, const QString &fieldName, const QVariantList &ports)
{
    QSet<QString> names;
    for (int i = 0; i < ports.size(); ++i) {
        const QVariant value = ports[i];
        const QString location = QString("%1[%2]").arg(fieldName).arg(i);
        if (!value.canConvert<QVariantMap>()) {
            appendIssue(NodeSchemaIssue::Error,
                        "port_not_object",
                        schema.id,
                        location,
                        "Port entry must be an object.");
            continue;
        }

        const QVariantMap port = value.toMap();
        const QString name = port.value("name").toString();
        const QString type = port.value("type").toString();
        if (name.isEmpty()) {
            appendIssue(NodeSchemaIssue::Error,
                        "empty_port_name",
                        schema.id,
                        location + ".name",
                        "Port must declare a name.");
        } else if (names.contains(name)) {
            appendIssue(NodeSchemaIssue::Warning,
                        "duplicate_port_name",
                        schema.id,
                        location + ".name",
                        QString("Duplicate %1 port name: %2").arg(fieldName, name));
        }
        names.insert(name);

        if (type.isEmpty()) {
            appendIssue(NodeSchemaIssue::Error,
                        "empty_port_type",
                        schema.id,
                        location + ".type",
                        "Port must declare a data type.");
        } else if (!DataTypeRegistry::isKnownType(type)) {
            appendIssue(NodeSchemaIssue::Error,
                        "unknown_port_type",
                        schema.id,
                        location + ".type",
                        QString("Unknown port data type: %1").arg(type));
        }
    }
}

void NodeSchemaRegistry::validateParams(const NodeSchema &schema)
{
    QSet<QString> names;
    for (int i = 0; i < schema.params.size(); ++i) {
        const QVariant value = schema.params[i];
        const QString location = QString("params[%1]").arg(i);
        if (!value.canConvert<QVariantMap>()) {
            appendIssue(NodeSchemaIssue::Error,
                        "param_not_object",
                        schema.id,
                        location,
                        "Parameter entry must be an object.");
            continue;
        }

        const QVariantMap param = value.toMap();
        const QString name = param.value("name").toString();
        const QString type = param.value("type").toString();
        if (name.isEmpty()) {
            appendIssue(NodeSchemaIssue::Error,
                        "empty_param_name",
                        schema.id,
                        location + ".name",
                        "Parameter must declare a name.");
        } else if (names.contains(name)) {
            appendIssue(NodeSchemaIssue::Warning,
                        "duplicate_param_name",
                        schema.id,
                        location + ".name",
                        QString("Duplicate parameter name: %1").arg(name));
        }
        names.insert(name);

        if (type.isEmpty()) {
            appendIssue(NodeSchemaIssue::Error,
                        "empty_param_type",
                        schema.id,
                        location + ".type",
                        "Parameter must declare a widget/data type.");
        }

        if (type.compare(QStringLiteral("ENUM"), Qt::CaseInsensitive) == 0
            && !param.value("options").canConvert<QVariantList>()) {
            appendIssue(NodeSchemaIssue::Warning,
                        "enum_param_without_options",
                        schema.id,
                        location + ".options",
                        QString("Enum parameter has no options: %1").arg(name));
        }
    }
}

void NodeSchemaRegistry::appendIssue(NodeSchemaIssue::Severity severity,
                                     const QString &code,
                                     const QString &nodeType,
                                     const QString &location,
                                     const QString &message)
{
    m_issues.append({severity, code, nodeType, location, message});
}
