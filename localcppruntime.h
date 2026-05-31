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
#include <QVariantMap>

#include <atomic>
#include <memory>

class LocalCppRuntime : public GraphRuntime
{
    Q_OBJECT
    Q_PROPERTY(QString documentId READ documentId WRITE setDocumentId NOTIFY documentIdChanged)
    Q_PROPERTY(bool releaseBackendAfterRun READ releaseBackendAfterRun WRITE setReleaseBackendAfterRun NOTIFY releaseBackendAfterRunChanged)
public:
    explicit LocalCppRuntime(NodeModel *nodeModel, ConnectionModel *connModel, QObject *parent = nullptr);
    ~LocalCppRuntime() override;

    void executeGraph() override;
    void cancelExecution() override;
    bool isRunning() const override;
    QString documentId() const;
    void setDocumentId(const QString &documentId);
    bool releaseBackendAfterRun() const;
    void setReleaseBackendAfterRun(bool release);
    Q_INVOKABLE bool hasPreviewImage(const QString &documentId, const QString &nodeId) const;
    Q_INVOKABLE void clearExecutionCache();
    Q_INVOKABLE void restartPythonBackend();
    Q_INVOKABLE bool freePythonBackendMemory();
    Q_INVOKABLE QVariantMap pythonBackendStatus();
    Q_INVOKABLE void shutdownRuntime();

signals:
    void documentIdChanged();
    void releaseBackendAfterRunChanged();

private slots:
    void handleWorkerFinished(const QStringList &executionOrder);
    void handleWorkerError(const QString &errorMessage);
    void handleWorkerCanceled();
    void handleWorkerNodeStateChanged(const QString &nodeId, const QString &state, const QString &message);

private:
    GraphSnapshot createSnapshot() const;
    void startWorker(const ExecutionPlan &plan);
    void applyValidationIssues(const ExecutionPlan &plan);
    void emitPreflightWarnings(const QList<RuntimeValidationIssue> &issues);
    void cleanupWorker();
    void setRunning(bool running);
    void emitRuntimeInfo(const QString &code, const QString &message);
    bool releasePythonBackendMemory(bool resetNodeStates,
                                    const QString &successCode,
                                    const QString &successMessage,
                                    const QString &failedCode);
    bool acquireExecutionLock();
    void releaseExecutionLock();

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
    bool m_releaseBackendAfterRun = false;
    bool m_holdsExecutionLock = false;
    bool m_shutdown = false;
};

#endif // LOCALCPPRUNTIME_H
