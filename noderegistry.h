#ifndef NODEREGISTRY_H
#define NODEREGISTRY_H

#include "pluginregistry.h"

#include <QHash>
#include <QList>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

struct NodeSchemaSource {
    QString id;
    QString title;
    QString version;
    QString rootPath;
    QString manifestPath;
    bool builtIn = false;

    QVariantMap toVariantMap() const;
};

struct NodeSchema {
    QString id;
    QString title;
    QString category;
    NodeSchemaSource source;
    QVariantList inputs;
    QVariantList outputs;
    QVariantList params;
    QVariantMap runtime;
    QVariantMap raw;

    QVariantMap toVariantMap() const;
    static NodeSchema fromVariantMap(const QVariantMap &map, const QString &category, const NodeSchemaSource &source);
};

struct NodeSchemaIssue {
    enum Severity {
        Warning,
        Error
    };

    Severity severity = Error;
    QString code;
    QString nodeType;
    QString location;
    QString message;

    bool isError() const { return severity == Error; }
    QString severityName() const;
    QVariantMap toVariantMap() const;
};

class NodeSchemaRegistry : public QObject
{
    Q_OBJECT
public:
    explicit NodeSchemaRegistry(QObject *parent = nullptr);

    Q_INVOKABLE QVariantList getNodeTypes() const;
    Q_INVOKABLE QVariantMap getNodeDefinition(const QString &typeId) const;
    Q_INVOKABLE QVariantMap getNodeSchema(const QString &typeId) const;
    Q_INVOKABLE QVariantList getSchemaIssues() const;
    Q_INVOKABLE QVariantList getSchemaSources() const;
    Q_INVOKABLE QVariantList getPlugins() const;
    Q_INVOKABLE QVariantList getPluginIssues() const;
    Q_INVOKABLE bool hasSchemaErrors() const;

    bool hasNodeDefinition(const QString &typeId) const;
    bool hasNodeSchema(const QString &typeId) const;
    NodeSchema nodeSchema(const QString &typeId) const;

private:
    void loadSources();
    void loadBuiltInSources();
    void loadPluginSources();
    void loadJsonSource(const QString &path, const NodeSchemaSource &source);
    void registerSchema(const NodeSchema &schema);
    void validateLoadedSchemas();
    void validateSchema(const NodeSchema &schema);
    void validatePorts(const NodeSchema &schema, const QString &fieldName, const QVariantList &ports);
    void validateParams(const NodeSchema &schema);
    void appendIssue(NodeSchemaIssue::Severity severity,
                     const QString &code,
                     const QString &nodeType,
                     const QString &location,
                     const QString &message);

    QVariantList m_nodeTypeTree;
    QHash<QString, NodeSchema> m_schemas;
    QList<NodeSchemaSource> m_sources;
    QList<NodeSchemaIssue> m_issues;
    PluginRegistry m_pluginRegistry;
};

#endif // NODEREGISTRY_H
