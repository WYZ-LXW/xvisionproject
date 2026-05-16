#include "workflowmanager.h"
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QUrl>

WorkflowManager::WorkflowManager(NodeModel *nodeModel, ConnectionModel *connModel, QObject *parent)
    : QObject(parent), m_nodeModel(nodeModel), m_connModel(connModel)
{
}

bool WorkflowManager::saveWorkflow(const QString &fileUrl)
{
    // 将 QML 传来的 file:/// 格式转换为本地绝对路径
    QString localPath = QUrl(fileUrl).toLocalFile();
    QFile file(localPath);
    if (!file.open(QIODevice::WriteOnly)) return false;

    QJsonObject rootObj;
    rootObj["nodes"] = m_nodeModel->toJson();
    rootObj["connections"] = m_connModel->toJson();

    QJsonDocument doc(rootObj);
    file.write(doc.toJson());
    return true;
}

int WorkflowManager::loadWorkflow(const QString &fileUrl)
{
    QString localPath = QUrl(fileUrl).toLocalFile();
    QFile file(localPath);
    if (!file.open(QIODevice::ReadOnly)) return -1;

    QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    QJsonObject rootObj = doc.object();

    // 先恢复节点，再恢复连线
    m_nodeModel->fromJson(rootObj["nodes"].toArray());
    m_connModel->fromJson(rootObj["connections"].toArray());

    // 找出目前最大的 Node ID 后缀，防止 QML 继续添加节点时 ID 冲突
    int maxNodeId = 0;
    QJsonArray nodes = rootObj["nodes"].toArray();
    for (const QJsonValue &v : nodes) {
        QString idStr = v.toObject()["id"].toString();
        int num = QString(idStr).replace("node_", "").toInt();
        if (num > maxNodeId) maxNodeId = num;
    }
    return maxNodeId;
}
