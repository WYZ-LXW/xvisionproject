#ifndef WORKFLOWMANAGER_H
#define WORKFLOWMANAGER_H

#include <QObject>
#include <QString>

#include "connectionmodel.h"
#include "nodemodel.h"

class WorkflowManager : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString currentFileUrl READ currentFileUrl NOTIFY currentFileUrlChanged)
    Q_PROPERTY(bool dirty READ dirty NOTIFY dirtyChanged)

public:
    explicit WorkflowManager(NodeModel *nodeModel, ConnectionModel *connModel, QObject *parent = nullptr);

    Q_INVOKABLE bool saveWorkflow(const QString &fileUrl);
    Q_INVOKABLE bool saveCurrentWorkflow();
    Q_INVOKABLE int loadWorkflow(const QString &fileUrl);
    Q_INVOKABLE QString currentWorkflowJson() const;
    Q_INVOKABLE QString cleanWorkflowJson() const;
    Q_INVOKABLE int loadWorkflowJson(const QString &jsonText);
    Q_INVOKABLE int restoreWorkflowJson(const QString &jsonText, const QString &fileUrl, bool dirty);
    Q_INVOKABLE int restoreWorkflowJsonWithCleanSnapshot(const QString &jsonText,
                                                         const QString &fileUrl,
                                                         const QString &cleanJson);
    Q_INVOKABLE int nodeCount() const;
    Q_INVOKABLE int connectionCount() const;
    Q_INVOKABLE void newWorkflow();
    Q_INVOKABLE bool hasCurrentFile() const;

    QString currentFileUrl() const;
    bool dirty() const;

signals:
    void currentFileUrlChanged();
    void dirtyChanged();

private:
    void markDirty();
    void recomputeDirty();
    void setCleanWorkflowJson(const QString &jsonText);
    void setDirty(bool dirty);
    void setCurrentFileUrl(const QString &fileUrl);

    NodeModel *m_nodeModel = nullptr;
    ConnectionModel *m_connModel = nullptr;
    QString m_currentFileUrl;
    QString m_cleanWorkflowJson;
    bool m_dirty = false;
};

#endif // WORKFLOWMANAGER_H
