#include "localcppruntime.h"

#include "graphcompiler.h"
#include "localexecutionworker.h"
#include "previewimageprovider.h"
#include "runtimecontract.h"

#include <QSet>
#include <QThread>
#include <QVariantMap>

extern PreviewImageProvider *g_imageProvider;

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
    cancelExecution();
    if (m_workerThread) {
        m_workerThread->quit();
        m_workerThread->wait();
    }
    if (m_pythonBackendSession) {
        m_pythonBackendSession->stopBlocking();
    }
    if (m_pythonBackendThread) {
        m_pythonBackendThread->quit();
        m_pythonBackendThread->wait();
    }
}

void LocalCppRuntime::executeGraph()
{
    if (m_running) {
        emit executionError("Workflow is already running.");
        return;
    }

    if (!m_nodeModel || !m_connModel) {
        emit executionError("Runtime is missing graph models.");
        return;
    }

    m_nodeModel->resetExecutionStates();
    const ExecutionPlan plan = GraphCompiler::compile(createSnapshot());
    if (!plan.isValid()) {
        applyValidationIssues(plan);
        emit executionValidationFailed(RuntimeContract::issuesToVariantList(plan.issues));
        emit executionError(plan.errorMessage());
        return;
    }

    m_cancelFlag = std::make_shared<std::atomic_bool>(false);
    startWorker(plan);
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

bool LocalCppRuntime::hasPreviewImage(const QString &documentId, const QString &nodeId) const
{
    return g_imageProvider && g_imageProvider->hasImage(documentId, nodeId);
}

void LocalCppRuntime::handleWorkerFinished(const QStringList &executionOrder)
{
    emit executionFinished(executionOrder);
    cleanupWorker();
}

void LocalCppRuntime::handleWorkerError(const QString &errorMessage)
{
    clearExecutionCache();
    emit executionError(errorMessage);
    cleanupWorker();
}

void LocalCppRuntime::handleWorkerCanceled()
{
    clearExecutionCache();
    emit executionCanceled();
    cleanupWorker();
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

void LocalCppRuntime::cleanupWorker()
{
    if (m_workerThread) {
        m_workerThread->quit();
    }
    m_worker.clear();
    m_cancelFlag.reset();
    setRunning(false);
}

void LocalCppRuntime::clearExecutionCache()
{
    m_executionCache.clear();
    emitRuntimeInfo("cache_cleared", "Execution cache cleared.");
}

void LocalCppRuntime::restartPythonBackend()
{
    if (m_running) {
        emitRuntimeInfo("backend_restart_skipped", "Python backend cannot restart while execution is running.");
        return;
    }

    if (m_pythonBackendSession) {
        m_pythonBackendSession->stopBlocking();
    }
    m_executionCache.clear();
    emitRuntimeInfo("backend_restarted", "Python backend restarted and execution cache cleared.");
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
