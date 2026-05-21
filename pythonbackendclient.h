#ifndef PYTHONBACKENDCLIENT_H
#define PYTHONBACKENDCLIENT_H

#include "nodeexecutionbackend.h"

#include <QByteArray>
#include <QProcess>
#include <QVariantMap>

#include <atomic>
#include <functional>
#include <memory>

class PythonBackendClient : public NodeExecutionBackend
{
public:
    PythonBackendClient();
    ~PythonBackendClient() override;

    QString backendId() const override;
    bool canExecute(const NodeData &node) const override;
    RuntimeResult execute(const NodeData &node, const RuntimeValueList &inputs) override;
    void setDiagnosticSink(std::function<void(const QVariantMap &)> sink);
    void setCancelFlag(std::shared_ptr<std::atomic_bool> cancelFlag);
    void stop();

private:
    bool ensureStarted(QString *errorMessage);
    QString pythonExecutable(QString *source) const;
    QVariantMap nodeToProtocolMap(const NodeData &node) const;
    bool encodeRuntimeValue(const RuntimeValue &value, const QString &requestId, int index, QVariantMap *out, QString *errorMessage) const;
    RuntimeResult decodeResponse(const QVariantMap &response) const;
    bool decodeRuntimeValue(const QVariantMap &valueMap, RuntimeValue *out, QString *errorMessage) const;
    bool readResponseLine(QByteArray *line, QString *errorMessage);
    bool handleBackendEvent(const QVariantMap &event);
    void stopProcess();

    QProcess m_process;
    QByteArray m_stdoutBuffer;
    std::function<void(const QVariantMap &)> m_diagnosticSink;
    std::shared_ptr<std::atomic_bool> m_cancelFlag;
    int m_responseTimeoutMs = 0;
    int m_requestCounter = 0;
};

#endif // PYTHONBACKENDCLIENT_H
