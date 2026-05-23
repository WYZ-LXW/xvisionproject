#include "workflowmanager.h"

#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QJsonValue>
#include <QUrl>

namespace {

constexpr int CurrentWorkflowSchemaVersion = 2;
constexpr int LegacyWorkflowSchemaVersion = 1;

QString localPathFromFileReference(const QString &fileReference)
{
    const QString trimmed = fileReference.trimmed();
    const QUrl url(trimmed);
    if (url.isLocalFile()) {
        return url.toLocalFile();
    }
    return trimmed;
}

QString fileUrlFromLocalPath(const QString &localPath)
{
    if (localPath.isEmpty()) {
        return {};
    }
    return QUrl::fromLocalFile(localPath).toString();
}

int workflowSchemaVersion(const QJsonObject &rootObj)
{
    if (!rootObj.contains("schemaVersion")) {
        return LegacyWorkflowSchemaVersion;
    }
    return rootObj.value("schemaVersion").toInt(0);
}

QJsonObject migrateWorkflowDocument(const QJsonObject &rootObj, bool *migrated)
{
    if (migrated) {
        *migrated = false;
    }

    const int schemaVersion = workflowSchemaVersion(rootObj);
    if (schemaVersion <= 0 || schemaVersion > CurrentWorkflowSchemaVersion) {
        return {};
    }

    QJsonObject migratedRoot = rootObj;
    if (schemaVersion == LegacyWorkflowSchemaVersion) {
        migratedRoot["schemaVersion"] = CurrentWorkflowSchemaVersion;
        if (migrated) {
            *migrated = true;
        }
    }

    if (!migratedRoot.value("nodes").isArray()) {
        migratedRoot["nodes"] = QJsonArray();
        if (migrated) {
            *migrated = true;
        }
    }
    if (!migratedRoot.value("connections").isArray()) {
        migratedRoot["connections"] = QJsonArray();
        if (migrated) {
            *migrated = true;
        }
    }

    return migratedRoot;
}

QJsonObject createWorkflowDocument(NodeModel *nodeModel, ConnectionModel *connModel)
{
    QJsonObject rootObj;
    rootObj["schemaVersion"] = CurrentWorkflowSchemaVersion;
    rootObj["nodes"] = nodeModel ? nodeModel->toJson() : QJsonArray();
    rootObj["connections"] = connModel ? connModel->toJson() : QJsonArray();
    return rootObj;
}

int maxNodeIdFromDocument(const QJsonObject &rootObj)
{
    int maxNodeId = 0;
    const QJsonArray nodes = rootObj.value("nodes").toArray();
    for (const QJsonValue &value : nodes) {
        QString idStr = value.toObject().value("id").toString();
        const int num = idStr.replace("node_", "").toInt();
        if (num > maxNodeId) {
            maxNodeId = num;
        }
    }
    return maxNodeId;
}

} // namespace

WorkflowManager::WorkflowManager(NodeModel *nodeModel, ConnectionModel *connModel, QObject *parent)
    : QObject(parent), m_nodeModel(nodeModel), m_connModel(connModel)
{
    if (m_nodeModel) {
        connect(m_nodeModel, &NodeModel::documentChanged, this, &WorkflowManager::markDirty);
    }
    if (m_connModel) {
        connect(m_connModel, &ConnectionModel::documentChanged, this, &WorkflowManager::markDirty);
    }
    setCleanWorkflowJson(currentWorkflowJson());
    setDirty(false);
}

bool WorkflowManager::saveWorkflow(const QString &fileUrl)
{
    const QString localPath = localPathFromFileReference(fileUrl);
    if (localPath.isEmpty()) {
        return false;
    }

    QFile file(localPath);
    if (!file.open(QIODevice::WriteOnly)) {
        return false;
    }

    const QJsonDocument doc(createWorkflowDocument(m_nodeModel, m_connModel));
    if (file.write(doc.toJson()) == -1) {
        return false;
    }
    setCurrentFileUrl(fileUrlFromLocalPath(localPath));
    setCleanWorkflowJson(QString::fromUtf8(doc.toJson(QJsonDocument::Compact)));
    setDirty(false);
    return true;
}

bool WorkflowManager::saveCurrentWorkflow()
{
    if (m_currentFileUrl.isEmpty()) {
        return false;
    }
    return saveWorkflow(m_currentFileUrl);
}

int WorkflowManager::loadWorkflow(const QString &fileUrl)
{
    const QString localPath = localPathFromFileReference(fileUrl);
    if (localPath.isEmpty()) {
        return -1;
    }

    QFile file(localPath);
    if (!file.open(QIODevice::ReadOnly)) {
        return -1;
    }

    QJsonParseError parseError;
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll(), &parseError);
    if (parseError.error != QJsonParseError::NoError || !doc.isObject()) {
        return -1;
    }

    bool migrated = false;
    const QJsonObject rootObj = migrateWorkflowDocument(doc.object(), &migrated);
    if (rootObj.isEmpty()) {
        return -1;
    }

    m_nodeModel->fromJson(rootObj["nodes"].toArray());
    m_connModel->fromJson(rootObj["connections"].toArray());
    setCurrentFileUrl(fileUrlFromLocalPath(localPath));
    setCleanWorkflowJson(migrated
                             ? QString::fromUtf8(QJsonDocument(doc.object()).toJson(QJsonDocument::Compact))
                             : currentWorkflowJson());
    recomputeDirty();

    return maxNodeIdFromDocument(rootObj);
}

QString WorkflowManager::currentWorkflowJson() const
{
    const QJsonDocument doc(createWorkflowDocument(m_nodeModel, m_connModel));
    return QString::fromUtf8(doc.toJson(QJsonDocument::Compact));
}

QString WorkflowManager::cleanWorkflowJson() const
{
    return m_cleanWorkflowJson;
}

int WorkflowManager::loadWorkflowJson(const QString &jsonText)
{
    return restoreWorkflowJson(jsonText, {}, true);
}

int WorkflowManager::restoreWorkflowJson(const QString &jsonText, const QString &fileUrl, bool dirty)
{
    QJsonParseError parseError;
    const QJsonDocument doc = QJsonDocument::fromJson(jsonText.toUtf8(), &parseError);
    if (parseError.error != QJsonParseError::NoError || !doc.isObject()) {
        return -1;
    }

    bool migrated = false;
    const QJsonObject rootObj = migrateWorkflowDocument(doc.object(), &migrated);
    if (rootObj.isEmpty()) {
        return -1;
    }

    m_nodeModel->fromJson(rootObj.value("nodes").toArray());
    m_connModel->fromJson(rootObj.value("connections").toArray());
    setCurrentFileUrl(fileUrl);
    setCleanWorkflowJson(dirty || migrated ? QString() : currentWorkflowJson());
    setDirty(dirty || migrated);
    return maxNodeIdFromDocument(rootObj);
}

int WorkflowManager::restoreWorkflowJsonWithCleanSnapshot(const QString &jsonText,
                                                          const QString &fileUrl,
                                                          const QString &cleanJson)
{
    QJsonParseError parseError;
    const QJsonDocument doc = QJsonDocument::fromJson(jsonText.toUtf8(), &parseError);
    if (parseError.error != QJsonParseError::NoError || !doc.isObject()) {
        return -1;
    }

    bool migrated = false;
    const QJsonObject rootObj = migrateWorkflowDocument(doc.object(), &migrated);
    if (rootObj.isEmpty()) {
        return -1;
    }

    m_nodeModel->fromJson(rootObj.value("nodes").toArray());
    m_connModel->fromJson(rootObj.value("connections").toArray());
    setCurrentFileUrl(fileUrl);
    setCleanWorkflowJson(cleanJson.isEmpty() && !migrated ? currentWorkflowJson() : cleanJson);
    recomputeDirty();
    if (migrated) {
        setDirty(true);
    }
    return maxNodeIdFromDocument(rootObj);
}

int WorkflowManager::nodeCount() const
{
    return m_nodeModel ? m_nodeModel->rowCount() : 0;
}

int WorkflowManager::connectionCount() const
{
    return m_connModel ? m_connModel->rowCount() : 0;
}

void WorkflowManager::newWorkflow()
{
    if (m_connModel) {
        m_connModel->clear();
    }
    if (m_nodeModel) {
        m_nodeModel->clear();
    }
    setCurrentFileUrl({});
    setCleanWorkflowJson(currentWorkflowJson());
    setDirty(false);
}

bool WorkflowManager::hasCurrentFile() const
{
    return !m_currentFileUrl.isEmpty();
}

QString WorkflowManager::currentFileUrl() const
{
    return m_currentFileUrl;
}

bool WorkflowManager::dirty() const
{
    return m_dirty;
}

void WorkflowManager::markDirty()
{
    recomputeDirty();
}

void WorkflowManager::recomputeDirty()
{
    setDirty(currentWorkflowJson() != m_cleanWorkflowJson);
}

void WorkflowManager::setCleanWorkflowJson(const QString &jsonText)
{
    m_cleanWorkflowJson = jsonText;
}

void WorkflowManager::setDirty(bool dirty)
{
    if (m_dirty == dirty) {
        return;
    }
    m_dirty = dirty;
    emit dirtyChanged();
}

void WorkflowManager::setCurrentFileUrl(const QString &fileUrl)
{
    if (m_currentFileUrl == fileUrl) {
        return;
    }
    m_currentFileUrl = fileUrl;
    emit currentFileUrlChanged();
}
