#include "pythonbackendsession.h"

#include "pythonbackendclient.h"
#include "runtimecontract.h"

#include <QMetaObject>
#include <QThread>
#include <QVariantMap>

PythonBackendSession::PythonBackendSession(QObject *parent)
    : QObject(parent)
{
}

PythonBackendSession::~PythonBackendSession()
{
    stopBlocking();
}

RuntimeResult PythonBackendSession::executeBlocking(const NodeData &node,
                                                    const RuntimeValueList &inputs,
                                                    std::shared_ptr<std::atomic_bool> cancelFlag)
{
    if (QThread::currentThread() == thread()) {
        return executeInSessionThread(node, inputs, std::move(cancelFlag));
    }

    RuntimeResult result = RuntimeResult::failure("Python backend invocation failed.");
    const bool invoked = QMetaObject::invokeMethod(
        this,
        [this, node, inputs, cancelFlag = std::move(cancelFlag), &result]() mutable {
            result = executeInSessionThread(node, inputs, std::move(cancelFlag));
        },
        Qt::BlockingQueuedConnection);

    if (!invoked) {
        return RuntimeResult::failure("Failed to invoke Python backend session.");
    }
    return result;
}

bool PythonBackendSession::freeMemoryBlocking(QString *errorMessage)
{
    if (QThread::currentThread() == thread()) {
        return freeMemoryInSessionThread(errorMessage);
    }

    bool released = false;
    QString localError;
    const bool invoked = QMetaObject::invokeMethod(
        this,
        [this, &released, &localError]() {
            released = freeMemoryInSessionThread(&localError);
        },
        Qt::BlockingQueuedConnection);

    if (!invoked) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Failed to invoke Python backend session.");
        }
        return false;
    }
    if (errorMessage) {
        *errorMessage = localError;
    }
    return released;
}

QVariantMap PythonBackendSession::runtimeStatusBlocking(QString *errorMessage)
{
    if (QThread::currentThread() == thread()) {
        return runtimeStatusInSessionThread(errorMessage);
    }

    QVariantMap status;
    QString localError;
    const bool invoked = QMetaObject::invokeMethod(
        this,
        [this, &status, &localError]() {
            status = runtimeStatusInSessionThread(&localError);
        },
        Qt::BlockingQueuedConnection);

    if (!invoked) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Failed to invoke Python backend session.");
        }
        return {};
    }
    if (errorMessage) {
        *errorMessage = localError;
    }
    return status;
}

void PythonBackendSession::stopBlocking()
{
    if (QThread::currentThread() == thread()) {
        stopInSessionThread();
        return;
    }

    QMetaObject::invokeMethod(this, [this]() { stopInSessionThread(); }, Qt::BlockingQueuedConnection);
}

RuntimeResult PythonBackendSession::executeInSessionThread(const NodeData &node,
                                                           const RuntimeValueList &inputs,
                                                           std::shared_ptr<std::atomic_bool> cancelFlag)
{
    PythonBackendClient *backend = client();
    backend->setCancelFlag(std::move(cancelFlag));
    const RuntimeResult result = backend->execute(node, inputs);
    backend->setCancelFlag(nullptr);
    return result;
}

bool PythonBackendSession::freeMemoryInSessionThread(QString *errorMessage)
{
    return client()->freeMemory(errorMessage);
}

QVariantMap PythonBackendSession::runtimeStatusInSessionThread(QString *errorMessage)
{
    if (!m_client) {
        QVariantMap status;
        status["backendStarted"] = false;
        return status;
    }
    return m_client->runtimeStatus(errorMessage);
}

void PythonBackendSession::stopInSessionThread()
{
    if (m_client) {
        m_client->stop();
        m_client.reset();
    }
}

PythonBackendClient *PythonBackendSession::client()
{
    if (!m_client) {
        m_client.reset(new PythonBackendClient());
        m_client->setDiagnosticSink([this](const QVariantMap &diagnostic) {
            emit runtimeDiagnostic(diagnostic);
        });
    }
    return m_client.get();
}

PythonBackendProxy::PythonBackendProxy(PythonBackendSession *session, std::shared_ptr<std::atomic_bool> cancelFlag)
    : m_session(session), m_cancelFlag(std::move(cancelFlag))
{
}

QString PythonBackendProxy::backendId() const
{
    return QStringLiteral("python");
}

bool PythonBackendProxy::canExecute(const NodeData &node) const
{
    return RuntimeContract::backendId(node) == backendId();
}

RuntimeResult PythonBackendProxy::execute(const NodeData &node, const RuntimeValueList &inputs)
{
    if (!m_session) {
        return RuntimeResult::failure("Python backend session is not available.");
    }
    return m_session->executeBlocking(node, inputs, m_cancelFlag);
}
