#ifndef WORKFLOWMANAGER_H
#define WORKFLOWMANAGER_H

#include <QObject>
#include "nodemodel.h"
#include "connectionmodel.h"

class WorkflowManager : public QObject
{
    Q_OBJECT
public:
    explicit WorkflowManager(NodeModel *nodeModel, ConnectionModel *connModel, QObject *parent = nullptr);

    // 暴露给 QML 的两个核心接口
    Q_INVOKABLE bool saveWorkflow(const QString &fileUrl);
    Q_INVOKABLE int loadWorkflow(const QString &fileUrl); // 返回最大的 node ID 供前端更新序号

private:
    NodeModel *m_nodeModel;
    ConnectionModel *m_connModel;
};

#endif // WORKFLOWMANAGER_H
