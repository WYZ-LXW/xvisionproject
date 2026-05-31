#include "localcppruntime.h"

#include "graphcompiler.h"
#include "localexecutionworker.h"
#include "modelpreflightvalidator.h"
#include "previewimageprovider.h"
#include "runtimecontract.h"
#include "workspacepaths.h"

#include <QSet>
#include <QThread>
#include <QVariantMap>

extern PreviewImageProvider *g_imageProvider;

namespace {

std::atomic_bool g_gpuExecutionLocked = false;

} // namespace

LocalCppRuntime::LocalCppRuntime(NodeModel *nodeModel, ConnectionModel *connModel, QObject *parent)
    : GraphRuntime(parent), m_nodeModel(nodeModel), m_connModel(connModel)
{
    auto *backendThread = new QThread(this);
    auto *backendSession = new PythonBackendSession();
    backendSession->moveToThread(backendThread);

    m_pythonBackendThread = backendThread;
    m_pythonBackendSession = backendSession;

    connect(backendSession, &PythonBackendSession::runtimeDiagnostic, this, &LocalCppRuntime::runtimeDiagnostic);
    connect(backendThread, &QThread::finished, backendSession, &QObject::deleteLater);
    backendThread->start();
}

LocalCppRuntime::~LocalCppRuntime()
{
    shutdownRuntime();
}

void LocalCppRuntime::executeGraph()
{
    if (m_shutdown) {
        emit executionError("Runtime is shutting down.");
        return;
    }

    if (m_running) {
        emit executionError("Workflow is already running.");
        return;
    }

    if (!m_nodeModel || !m_connModel) {
        emit executionError("Runtime is missing graph models.");
        return;
    }

    m_nodeModel->resetExecutionStates();
    ExecutionPlan plan = GraphCompiler::compile(createSnapshot());
    if (!plan.isValid()) {
        applyValidationIssues(plan);
        emit executionValidationFailed(RuntimeContract::issuesToVariantList(plan.issues));
        emit executionError(plan.errorMessage());
        return;
    }

    const QList<RuntimeValidationIssue> preflightIssues = ModelPreflightValidator::validate(plan.snapshot,
                                                                                           plan.activeNodeIds,
                                                                                           WorkspacePaths::workspaceRoot());
    plan.issues += preflightIssues;
    if (!plan.isValid()) {
        applyValidationIssues(plan);
        emit executionValidationFailed(RuntimeContract::issuesToVariantList(plan.issues));
        emit executionError(plan.errorMessage());
        return;
    }

    if (!acquireExecutionLock()) {
        emit executionError("Another workflow is already using the AI runtime. Queue the workflow or wait for the current run to finish.");
        return;
    }

    m_cancelFlag = std::make_shared<std::atomic_bool>(false);
    startWorker(plan);
    emitPreflightWarnings(preflightIssues);
}

void LocalCppRuntime::cancelExecution()
{
    if (!m_running || !m_cancelFlag) {
        return;
    }
    m_cancelFlag->store(true);
}

bool LocalCppRuntime::isRunning() const
{
    return m_running;
}

QString LocalCppRuntime::documentId() const
{
    return m_documentId;
}

void LocalCppRuntime::setDocumentId(const QString &documentId)
{
    const QString nextDocumentId = documentId.trimmed().isEmpty()
        ? QStringLiteral("tab_default")
        : documentId.trimmed();
    if (m_documentId == nextDocumentId) {
        return;
    }

    m_documentId = nextDocumentId;
    emit documentIdChanged();
}

bool LocalCppRuntime::releaseBackendAfterRun() const
{
    return m_releaseBackendAfterRun;
}

void LocalCppRuntime::setReleaseBackendAfterRun(bool release)
{
    if (m_releaseBackendAfterRun == release) {
        return;
    }

    m_releaseBackendAfterRun = release;
    emit releaseBackendAfterRunChanged();
}

bool LocalCppRuntime::hasPreviewImage(const QString &documentId, const QString &nodeId) const
{
    return g_imageProvider && g_imageProvider->hasImage(documentId, nodeId);
}

void LocalCppRuntime::handleWorkerFinished(const QStringList &executionOrder)
{
    cleanupWorker();
    if (m_releaseBackendAfterRun) {
        releasePythonBackendMemory(false,
                                   "backend_memory_released_after_run",
                                   "Python backend memory released after workflow run.",
                                   "backend_free_after_run_failed");
    }
    emit executionFinished(executionOrder);
}

void LocalCppRuntime::handleWorkerError(const QString &errorMessage)
{
    m_executionCache.clear();
    cleanupWorker();
    if (m_releaseBackendAfterRun) {
        releasePythonBackendMemory(false,
                                   "backend_memory_released_after_run",
                                   "Python backend memory released after workflow run.",
                                   "backend_free_after_run_failed");
    }
    emit executionError(errorMessage);
}

void LocalCppRuntime::handleWorkerCanceled()
{
    m_executionCache.clear();
    cleanupWorker();
    if (m_releaseBackendAfterRun) {
        releasePythonBackendMemory(false,
                                   "backend_memory_released_after_run",
                                   "Python backend memory released after workflow run.",
                                   "backend_free_after_run_failed");
    }
    emit executionCanceled();
}

void LocalCppRuntime::handleWorkerNodeStateChanged(const QString &nodeId, const QString &state, const QString &message)
{
    if (m_nodeModel) {
        m_nodeModel->setNodeState(nodeId, state, message);
    }
    emit nodeStateChanged(nodeId, state, message);
}

GraphSnapshot LocalCppRuntime::createSnapshot() const
{
    GraphSnapshot snapshot;
    snapshot.nodes = m_nodeModel->getAllNodes();
    snapshot.connections = m_connModel->getAllConnections();
    return snapshot;
}

void LocalCppRuntime::startWorker(const ExecutionPlan &plan)
{
    auto *thread = new QThread(this);
    auto *worker = new LocalExecutionWorker(plan,
                                            m_cancelFlag,
                                            &m_executionCache,
                                            m_pythonBackendSession,
                                            m_documentId);
    worker->moveToThread(thread);

    m_workerThread = thread;
    m_worker = worker;

    connect(thread, &QThread::started, worker, &LocalExecutionWorker::run);
    connect(worker, &LocalExecutionWorker::executionFinished, this, &LocalCppRuntime::handleWorkerFinished);
    connect(worker, &LocalExecutionWorker::executionError, this, &LocalCppRuntime::handleWorkerError);
    connect(worker, &LocalExecutionWorker::executionCanceled, this, &LocalCppRuntime::handleWorkerCanceled);
    connect(worker, &LocalExecutionWorker::nodeStateChanged, this, &LocalCppRuntime::handleWorkerNodeStateChanged);
    connect(worker, &LocalExecutionWorker::nodePreviewUpdated, this, &LocalCppRuntime::nodePreviewUpdated);
    connect(worker, &LocalExecutionWorker::runtimeDiagnostic, this, &LocalCppRuntime::runtimeDiagnostic);
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_workerThread.data() == thread) {
            m_workerThread.clear();
        }
    });
    connect(thread, &QThread::finished, worker, &QObject::deleteLater);
    connect(thread, &QThread::finished, thread, &QObject::deleteLater);

    setRunning(true);
    emit executionStarted();
    thread->start();
}

void LocalCppRuntime::applyValidationIssues(const ExecutionPlan &plan)
{
    QSet<QString> touchedNodes;
    for (const RuntimeValidationIssue &issue : plan.issues) {
        if (!issue.nodeId.isEmpty() && m_nodeModel) {
            m_nodeModel->setNodeState(issue.nodeId, "failed", issue.message);
            touchedNodes.insert(issue.nodeId);
        }
    }

    if (!m_nodeModel || !touchedNodes.isEmpty()) {
        return;
    }

    for (const NodeData &node : plan.snapshot.nodes) {
        m_nodeModel->setNodeState(node.id, "skipped", "Validation failed");
    }
}

void LocalCppRuntime::emitPreflightWarnings(const QList<RuntimeValidationIssue> &issues)
{
    for (const RuntimeValidationIssue &issue : issues) {
        if (issue.isError()) {
            continue;
        }
        QVariantMap diagnostic = issue.toVariantMap();
        diagnostic["source"] = QStringLiteral("Preflight");
        emit runtimeDiagnostic(diagnostic);
    }
}

void LocalCppRuntime::cleanupWorker()
{
    QPointer<QThread> workerThread = m_workerThread;
    if (workerThread) {
        workerThread->quit();
        if (workerThread != QThread::currentThread()) {
            workerThread->wait();
        }
        if (m_workerThread.data() == workerThread.data()) {
            m_workerThread.clear();
        }
    }
    m_worker.clear();
    m_cancelFlag.reset();
    releaseExecutionLock();
    setRunning(false);
}

void LocalCppRuntime::clearExecutionCache()
{
    m_executionCache.clear();
    if (m_nodeModel) {
        m_nodeModel->resetExecutionStates();
    }
    emitRuntimeInfo("cache_cleared", "Execution cache cleared.");
}

void LocalCppRuntime::restartPythonBackend()
{
    if (m_shutdown) {
        return;
    }

    if (m_running) {
        emitRuntimeInfo("backend_restart_skipped", "Python backend cannot restart while execution is running.");
        return;
    }

    if (m_pythonBackendSession) {
        m_pythonBackendSession->stopBlocking();
    }
    m_executionCache.clear();
    if (m_nodeModel) {
        m_nodeModel->resetExecutionStates();
    }
    emitRuntimeInfo("backend_restarted", "Python backend restarted and execution cache cleared.");
}

bool LocalCppRuntime::freePythonBackendMemory()
{
    if (m_shutdown) {
        return false;
    }

    return releasePythonBackendMemory(true,
                                      "backend_memory_released",
                                      "Python backend memory released and execution cache cleared.",
                                      "backend_free_failed");
}

QVariantMap LocalCppRuntime::pythonBackendStatus()
{
    QVariantMap status;
    status["documentId"] = m_documentId;
    status["running"] = m_running;

    if (m_running) {
        status["backendStarted"] = true;
        status["statusUnavailable"] = true;
        status["message"] = "Backend status is unavailable while the workflow is running.";
        return status;
    }

    QString errorMessage;
    if (m_pythonBackendSession) {
        const QVariantMap backendStatus = m_pythonBackendSession->runtimeStatusBlocking(&errorMessage);
        for (auto it = backendStatus.cbegin(); it != backendStatus.cend(); ++it) {
            status.insert(it.key(), it.value());
        }
    } else {
        status["backendStarted"] = false;
    }
    if (!errorMessage.isEmpty()) {
        status["statusError"] = errorMessage;
    }
    return status;
}

void LocalCppRuntime::shutdownRuntime()
{
    if (m_shutdown) {
        return;
    }
    m_shutdown = true;

    cancelExecution();
    if (m_workerThread) {
        m_workerThread->quit();
        m_workerThread->wait();
        m_workerThread.clear();
    }
    m_worker.clear();
    m_cancelFlag.reset();
    releaseExecutionLock();
    setRunning(false);

    if (m_pythonBackendSession) {
        m_pythonBackendSession->stopBlocking();
    }
    if (m_pythonBackendThread) {
        m_pythonBackendThread->quit();
        m_pythonBackendThread->wait();
        m_pythonBackendThread.clear();
    }
    m_pythonBackendSession.clear();
    m_executionCache.clear();
}

void LocalCppRuntime::setRunning(bool running)
{
    if (m_running == running) {
        return;
    }
    m_running = running;
    emit runningChanged();
}

void LocalCppRuntime::emitRuntimeInfo(const QString &code, const QString &message)
{
    QVariantMap diagnostic;
    diagnostic["source"] = "Runtime";
    diagnostic["severity"] = "info";
    diagnostic["code"] = code;
    diagnostic["message"] = message;
    emit runtimeDiagnostic(diagnostic);
}

bool LocalCppRuntime::releasePythonBackendMemory(bool resetNodeStates,
                                                 const QString &successCode,
                                                 const QString &successMessage,
                                                 const QString &failedCode)
{
    if (m_shutdown) {
        return false;
    }

    if (m_running) {
        emitRuntimeInfo("backend_free_skipped", "Python backend memory cannot be released while execution is running.");
        return false;
    }

    QString errorMessage;
    const bool released = !m_pythonBackendSession || m_pythonBackendSession->freeMemoryBlocking(&errorMessage);
    if (!released) {
        emitRuntimeInfo(failedCode, QString("Failed to release Python backend memory: %1").arg(errorMessage));
        return false;
    }

    m_executionCache.clear();
    if (resetNodeStates && m_nodeModel) {
        m_nodeModel->resetExecutionStates();
    }
    emitRuntimeInfo(successCode, successMessage);
    return true;
}

bool LocalCppRuntime::acquireExecutionLock()
{
    bool expected = false;
    if (!g_gpuExecutionLocked.compare_exchange_strong(expected, true)) {
        return false;
    }

    m_holdsExecutionLock = true;
    return true;
}

void LocalCppRuntime::releaseExecutionLock()
{
    if (!m_holdsExecutionLock) {
        return;
    }

    m_holdsExecutionLock = false;
    g_gpuExecutionLocked.store(false);
}
