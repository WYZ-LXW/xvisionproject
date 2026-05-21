#include "workflowmanager.h"

#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QJsonValue>
#include <QUrl>

namespace {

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

    QJsonObject rootObj;
    rootObj["schemaVersion"] = 2;
    rootObj["nodes"] = m_nodeModel->toJson();
    rootObj["connections"] = m_connModel->toJson();

    QJsonDocument doc(rootObj);
    if (file.write(doc.toJson()) == -1) {
        return false;
    }
    setCurrentFileUrl(fileUrlFromLocalPath(localPath));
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

    const QJsonObject rootObj = doc.object();
    m_nodeModel->fromJson(rootObj["nodes"].toArray());
    m_connModel->fromJson(rootObj["connections"].toArray());
    setCurrentFileUrl(fileUrlFromLocalPath(localPath));
    setDirty(false);

    int maxNodeId = 0;
    const QJsonArray nodes = rootObj["nodes"].toArray();
    for (const QJsonValue &value : nodes) {
        QString idStr = value.toObject()["id"].toString();
        const int num = idStr.replace("node_", "").toInt();
        if (num > maxNodeId) {
            maxNodeId = num;
        }
    }
    return maxNodeId;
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
    setDirty(true);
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
