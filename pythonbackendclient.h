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
    bool freeMemory(QString *errorMessage);
    QVariantMap runtimeStatus(QString *errorMessage);
    void setDiagnosticSink(std::function<void(const QVariantMap &)> sink);
    void setCancelFlag(std::shared_ptr<std::atomic_bool> cancelFlag);
    void stop();

private:
    bool ensureStarted(QString *errorMessage);
    bool isStarted() const;
    QString pythonExecutable(QString *source) const;
    QVariantMap nodeToProtocolMap(const NodeData &node) const;
    bool encodeRuntimeValue(const RuntimeValue &value, const QString &requestId, int index, QVariantMap *out, QString *errorMessage) const;
    RuntimeResult decodeResponse(const QVariantMap &response) const;
    bool decodeRuntimeValue(const QVariantMap &valueMap, RuntimeValue *out, QString *errorMessage) const;
    bool readResponseLine(QByteArray *line, QString *errorMessage);
    bool handleBackendEvent(const QVariantMap &event);
    void drainProcessOutput();
    void recordStdoutNoise(const QByteArray &line);
    QString stderrTail() const;
    void stopProcess();

    QProcess m_process;
    QByteArray m_stdoutBuffer;
    QByteArray m_stderrBuffer;
    std::function<void(const QVariantMap &)> m_diagnosticSink;
    std::shared_ptr<std::atomic_bool> m_cancelFlag;
    int m_responseTimeoutMs = 0;
    int m_requestCounter = 0;
};

#endif // PYTHONBACKENDCLIENT_H
