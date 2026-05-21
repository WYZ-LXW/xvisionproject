#include "nodemodel.h"
#include "noderegistry.h"

#include <QJsonValue>

namespace {

QVariant migrateParamValue(const QString &name, const QVariant &value)
{
    if (name != "filename" || !value.canConvert<QString>()) {
        return value;
    }

    QString path = value.toString()
        .remove(QChar(0x202A))
        .remove(QChar(0x202B))
        .remove(QChar(0x202C))
        .trimmed();

    const QString oldSuffix = "sizectorcameraproject2/data/output/output.png";
    if (path.replace('\\', '/').endsWith(oldSuffix, Qt::CaseInsensitive)) {
        return "data/output/output.png";
    }

    return path;
}

QVariantList migrateParamList(QVariantList params)
{
    for (int i = 0; i < params.size(); ++i) {
        QVariantMap paramMap = params[i].toMap();
        const QString name = paramMap.value("name").toString();
        if (!name.isEmpty() && paramMap.contains("value")) {
            paramMap["value"] = migrateParamValue(name, paramMap.value("value"));
            params[i] = paramMap;
        }
    }

    return params;
}

QVariantList applyParamValues(QVariantList params, const QJsonObject &paramValues)
{
    if (paramValues.isEmpty()) {
        return migrateParamList(params);
    }

    for (int i = 0; i < params.size(); ++i) {
        QVariantMap paramMap = params[i].toMap();
        const QString name = paramMap.value("name").toString();
        if (!name.isEmpty() && paramValues.contains(name)) {
            paramMap["value"] = migrateParamValue(name, paramValues.value(name).toVariant());
            params[i] = paramMap;
        }
    }

    return migrateParamList(params);
}

QJsonObject paramValuesToJson(const QVariantList &params)
{
    QJsonObject values;

    for (const QVariant &param : params) {
        const QVariantMap paramMap = param.toMap();
        const QString name = paramMap.value("name").toString();
        if (!name.isEmpty() && paramMap.contains("value")) {
            values.insert(name, QJsonValue::fromVariant(paramMap.value("value")));
        }
    }

    return values;
}

} // namespace

NodeModel::NodeModel(QObject *parent)
    : NodeModel(nullptr, parent)
{
}

NodeModel::NodeModel(NodeSchemaRegistry *registry, QObject *parent)
    : QAbstractListModel(parent), m_registry(registry)
{
}

int NodeModel::rowCount(const QModelIndex &parent) const
{
    if (parent.isValid()) return 0;
    return m_nodes.size();
}

QVariant NodeModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_nodes.size()) return QVariant();

    const NodeData &node = m_nodes[index.row()];

    switch (role) {
    case IdRole: return node.id;
    case TypeRole: return node.type;
    case TitleRole: return node.title;
    case XRole: return node.x;
    case YRole: return node.y;
    case InputsRole: return node.inputs;
    case OutputsRole: return node.outputs;
    case ParamsRole: return node.params;
    case RuntimeRole: return node.runtime;
    case ExecutionStateRole: return node.executionState;
    case ExecutionMessageRole: return node.executionMessage;
    default: return QVariant();
    }
}

QHash<int, QByteArray> NodeModel::roleNames() const
{
    // 将 C++ 的 Role 映射为 QML 中可以直接使用的变量名
    QHash<int, QByteArray> roles;
    roles[IdRole] = "nodeId";
    roles[TypeRole] = "nodeType";
    roles[TitleRole] = "title";
    roles[XRole] = "x";
    roles[YRole] = "y";
    roles[InputsRole] = "inputs";
    roles[OutputsRole] = "outputs";
    roles[ParamsRole] = "params";
    roles[RuntimeRole] = "runtime";
    roles[ExecutionStateRole] = "executionState";
    roles[ExecutionMessageRole] = "executionMessage";
    return roles;
}

void NodeModel::addNode(const QVariantMap &nodeMap)
{
    // 1. 通知 UI 准备插入新行
    beginInsertRows(QModelIndex(), m_nodes.size(), m_nodes.size());

    // 2. 解析 QML 传来的数据
    NodeData node;
    node.id = nodeMap.value("nodeId").toString();
    node.type = nodeMap.value("nodeType").toString();
    node.title = nodeMap.value("title").toString();
    node.x = nodeMap.value("x").toReal();
    node.y = nodeMap.value("y").toReal();
    node.inputs = nodeMap.value("inputs").toList();
    node.outputs = nodeMap.value("outputs").toList();
    node.params = nodeMap.value("params").toList();
    node.runtime = nodeMap.value("runtime").toMap();
    node.executionState = "idle";

    // 3. 写入底层数组
    m_nodes.append(node);

    // 4. 通知 UI 插入完成，UI 会自动孵化出一个新的 Node.qml
    endInsertRows();
    emit documentChanged();
    emit nodeContentChanged(node.id);
}

void NodeModel::addNodeFromDefinition(const QString &nodeId, const QString &typeId, qreal x, qreal y)
{
    beginInsertRows(QModelIndex(), m_nodes.size(), m_nodes.size());
    m_nodes.append(createNodeFromDefinition(nodeId, typeId, x, y));
    endInsertRows();
    emit documentChanged();
    emit nodeContentChanged(nodeId);
}

void NodeModel::moveNode(const QString &id, qreal x, qreal y)
{
    for (int i = 0; i < m_nodes.size(); ++i) {
        if (m_nodes[i].id == id) {
            if (qFuzzyCompare(m_nodes[i].x, x) && qFuzzyCompare(m_nodes[i].y, y)) {
                return;
            }

            m_nodes[i].x = x;
            m_nodes[i].y = y;

            // 通知 UI 这个节点的 X 和 Y 角色发生了变化
            QModelIndex index = createIndex(i, 0);
            emit dataChanged(index, index, {XRole, YRole});
            emit documentChanged();
            emit nodeContentChanged(id);
            break;
        }
    }
}

QVariantMap NodeModel::getNode(const QString &id) const
{
    QVariantMap map;
    for (const auto &node : m_nodes) {
        if (node.id == id) {
            map["nodeId"] = node.id;
            map["nodeType"] = node.type;
            map["title"] = node.title;
            map["x"] = node.x;
            map["y"] = node.y;
            map["inputs"] = node.inputs;
            map["outputs"] = node.outputs;
            map["params"] = node.params;
            map["runtime"] = node.runtime;
            break;
        }
    }
    return map;
}

void NodeModel::updateNodeParam(const QString &nodeId, const QString &paramName, const QVariant &newValue)
{
    for (int i = 0; i < m_nodes.size(); ++i) {
        if (m_nodes[i].id == nodeId) {
            // 获取并修改参数列表
            QVariantList params = m_nodes[i].params;
            bool found = false;

            for (int j = 0; j < params.size(); ++j) {
                QVariantMap paramMap = params[j].toMap();
                if (paramMap.value("name").toString() == paramName) {
                    if (paramMap.value("value") == newValue) {
                        return;
                    }
                    paramMap["value"] = newValue;
                    params[j] = paramMap;
                    found = true;
                    break;
                }
            }

            if (found) {
                m_nodes[i].params = params;
                // 发射信号通知 QML 刷新 ParamsRole
                QModelIndex index = createIndex(i, 0);
                emit dataChanged(index, index, {ParamsRole});
                emit documentChanged();
                emit nodeContentChanged(nodeId);
            }
            break;
        }
    }
}

void NodeModel::setNodeState(const QString &nodeId, const QString &state, const QString &message)
{
    for (int i = 0; i < m_nodes.size(); ++i) {
        if (m_nodes[i].id == nodeId) {
            if (m_nodes[i].executionState == state && m_nodes[i].executionMessage == message) {
                return;
            }

            m_nodes[i].executionState = state;
            m_nodes[i].executionMessage = message;
            QModelIndex index = createIndex(i, 0);
            emit dataChanged(index, index, {ExecutionStateRole, ExecutionMessageRole});
            return;
        }
    }
}

void NodeModel::resetExecutionStates()
{
    if (m_nodes.isEmpty()) {
        return;
    }

    for (NodeData &node : m_nodes) {
        node.executionState = "idle";
        node.executionMessage.clear();
    }

    QModelIndex first = createIndex(0, 0);
    QModelIndex last = createIndex(m_nodes.size() - 1, 0);
    emit dataChanged(first, last, {ExecutionStateRole, ExecutionMessageRole});
}

QStringList NodeModel::getAllNodeIds() const
{
    QStringList ids;
    for (const auto &node : m_nodes) {
        ids.append(node.id);
    }
    return ids;
}


void NodeModel::clear()
{
    const bool hadNodes = !m_nodes.isEmpty();
    beginResetModel();
    m_nodes.clear();
    endResetModel();
    if (hadNodes) {
        emit documentChanged();
        emit nodeContentChanged(QString());
    }
}

QJsonArray NodeModel::toJson() const
{
    QJsonArray arr;
    for (const auto &node : m_nodes) {
        QJsonObject obj;
        obj["id"] = node.id;
        obj["type"] = node.type;
        obj["x"] = node.x;
        obj["y"] = node.y;
        obj["paramValues"] = paramValuesToJson(node.params);
        arr.append(obj);
    }
    return arr;
}

void NodeModel::fromJson(const QJsonArray &jsonArray)
{
    clear();
    if (jsonArray.isEmpty()) return;

    QList<NodeData> loadedNodes;
    for (const QJsonValue &val : jsonArray) {
        QJsonObject obj = val.toObject();
        const QString id = obj["id"].toString();
        const QString type = obj["type"].toString();
        const qreal x = obj["x"].toDouble();
        const qreal y = obj["y"].toDouble();

        NodeData node;
        if (obj.contains("inputs") || obj.contains("outputs") || obj.contains("params")) {
            // Legacy workflow format: full node definitions were embedded in the document.
            const QVariantList legacyParams = obj["params"].toArray().toVariantList();
            if (m_registry && m_registry->hasNodeDefinition(type)) {
                node = createNodeFromDefinition(id, type, x, y);
                node.params = applyParamValues(node.params, paramValuesToJson(legacyParams));
            } else {
                node.id = id;
                node.type = type;
                node.title = obj["title"].toString();
                node.x = x;
                node.y = y;
                node.inputs = obj["inputs"].toArray().toVariantList();
                node.outputs = obj["outputs"].toArray().toVariantList();
                node.params = migrateParamList(legacyParams);
                node.runtime = obj["runtime"].toObject().toVariantMap();
                node.executionState = "idle";
            }
        } else {
            // Current workflow format: store only instance data and hydrate from NodeSchemaRegistry.
            node = createNodeFromDefinition(id, type, x, y);
            node.params = applyParamValues(node.params, obj["paramValues"].toObject());
        }

        loadedNodes.append(node);
    }

    if (loadedNodes.isEmpty()) return;

    beginInsertRows(QModelIndex(), 0, loadedNodes.size() - 1);
    m_nodes = loadedNodes;
    endInsertRows();
}


NodeData NodeModel::getNodeById(const QString &id) const
{
    for (const auto &node : m_nodes) {
        if (node.id == id) return node;
    }
    return NodeData(); // 返回空
}

QList<NodeData> NodeModel::getAllNodes() const
{
    return m_nodes;
}

void NodeModel::removeNode(const QString &nodeId)
{
    for (int i = 0; i < m_nodes.size(); ++i) {
        if (m_nodes[i].id == nodeId) {
            beginRemoveRows(QModelIndex(), i, i);
            m_nodes.removeAt(i);
            endRemoveRows();
            emit documentChanged();
            emit nodeContentChanged(nodeId);
            break;
        }
    }
}

NodeData NodeModel::createNodeFromDefinition(const QString &nodeId, const QString &typeId, qreal x, qreal y) const
{
    NodeData node;
    node.id = nodeId;
    node.type = typeId;
    node.title = typeId;
    node.x = x;
    node.y = y;
    node.executionState = "idle";

    if (!m_registry) {
        return node;
    }

    const QVariantMap definition = m_registry->getNodeDefinition(typeId);
    if (definition.isEmpty()) {
        node.title = QString("Missing Node (%1)").arg(typeId);
        return node;
    }

    node.title = definition.value("title").toString();
    if (node.title.isEmpty()) {
        node.title = typeId;
    }
    node.inputs = definition.value("inputs").toList();
    node.outputs = definition.value("outputs").toList();
    node.params = definition.value("params").toList();
    node.runtime = definition.value("runtime").toMap();

    return node;
}
