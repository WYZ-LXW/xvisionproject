#ifndef LOCALCPPRUNTIME_H
#define LOCALCPPRUNTIME_H

#include "connectionmodel.h"
#include "executioncache.h"
#include "executionplan.h"
#include "graphruntime.h"
#include "graphsnapshot.h"
#include "localexecutionworker.h"
#include "nodemodel.h"
#include "pythonbackendsession.h"

#include <QPointer>
#include <QThread>

#include <atomic>
#include <memory>

class LocalCppRuntime : public GraphRuntime
{
    Q_OBJECT
    Q_PROPERTY(QString documentId READ documentId WRITE setDocumentId NOTIFY documentIdChanged)
public:
    explicit LocalCppRuntime(NodeModel *nodeModel, ConnectionModel *connModel, QObject *parent = nullptr);
    ~LocalCppRuntime() override;

    void executeGraph() override;
    void cancelExecution() override;
    bool isRunning() const override;
    QString documentId() const;
    void setDocumentId(const QString &documentId);
    Q_INVOKABLE bool hasPreviewImage(const QString &documentId, const QString &nodeId) const;
    Q_INVOKABLE void clearExecutionCache();
    Q_INVOKABLE void restartPythonBackend();

signals:
    void documentIdChanged();

private slots:
    void handleWorkerFinished(const QStringList &executionOrder);
    void handleWorkerError(const QString &errorMessage);
    void handleWorkerCanceled();
    void handleWorkerNodeStateChanged(const QString &nodeId, const QString &state, const QString &message);

private:
    GraphSnapshot createSnapshot() const;
    void startWorker(const ExecutionPlan &plan);
    void applyValidationIssues(const ExecutionPlan &plan);
    void cleanupWorker();
    void setRunning(bool running);
    void emitRuntimeInfo(const QString &code, const QString &message);

    NodeModel *m_nodeModel;
    ConnectionModel *m_connModel;
    ExecutionCache m_executionCache;
    QPointer<QThread> m_workerThread;
    QPointer<LocalExecutionWorker> m_worker;
    QPointer<QThread> m_pythonBackendThread;
    QPointer<PythonBackendSession> m_pythonBackendSession;
    std::shared_ptr<std::atomic_bool> m_cancelFlag;
    QString m_documentId = QStringLiteral("tab_default");
    bool m_running = false;
};

#endif // LOCALCPPRUNTIME_H
