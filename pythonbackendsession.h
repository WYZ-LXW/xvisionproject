#ifndef PYTHONBACKENDSESSION_H
#define PYTHONBACKENDSESSION_H

#include "nodeexecutionbackend.h"

#include <QObject>

#include <atomic>
#include <memory>

class PythonBackendClient;

class PythonBackendSession : public QObject
{
    Q_OBJECT
public:
    explicit PythonBackendSession(QObject *parent = nullptr);
    ~PythonBackendSession() override;

    RuntimeResult executeBlocking(const NodeData &node,
                                  const RuntimeValueList &inputs,
                                  std::shared_ptr<std::atomic_bool> cancelFlag);
    void stopBlocking();

signals:
    void runtimeDiagnostic(const QVariantMap &diagnostic);

private:
    RuntimeResult executeInSessionThread(const NodeData &node,
                                         const RuntimeValueList &inputs,
                                         std::shared_ptr<std::atomic_bool> cancelFlag);
    void stopInSessionThread();
    PythonBackendClient *client();

    std::unique_ptr<PythonBackendClient> m_client;
};

class PythonBackendProxy final : public NodeExecutionBackend
{
public:
    PythonBackendProxy(PythonBackendSession *session, std::shared_ptr<std::atomic_bool> cancelFlag);

    QString backendId() const override;
    bool canExecute(const NodeData &node) const override;
    RuntimeResult execute(const NodeData &node, const RuntimeValueList &inputs) override;

private:
    PythonBackendSession *m_session = nullptr;
    std::shared_ptr<std::atomic_bool> m_cancelFlag;
};

#endif // PYTHONBACKENDSESSION_H
