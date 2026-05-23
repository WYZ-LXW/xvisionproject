#ifndef LOCALEXECUTIONWORKER_H
#define LOCALEXECUTIONWORKER_H

#include "executionplan.h"
#include "executioncache.h"
#include "runtimevalue.h"

#include <QObject>
#include <QHash>
#include <QStringList>
#include <QVariantMap>

#include <atomic>
#include <memory>

class WorkerDataBus {
public:
    void setValue(const QString &key, const RuntimeValue &value, const QString &signature)
    {
        m_data[key] = value;
        m_signatures[key] = signature;
    }
    RuntimeValue getValue(const QString &key) const { return m_data.value(key); }
    QString getSignature(const QString &key) const { return m_signatures.value(key); }

private:
    QHash<QString, RuntimeValue> m_data;
    QHash<QString, QString> m_signatures;
};

class PythonBackendSession;

class LocalExecutionWorker : public QObject
{
    Q_OBJECT
public:
    explicit LocalExecutionWorker(const ExecutionPlan &plan,
                                  std::shared_ptr<std::atomic_bool> cancelFlag,
                                  ExecutionCache *cache,
                                  PythonBackendSession *pythonSession,
                                  const QString &documentId,
                                  QObject *parent = nullptr);

public slots:
    void run();

signals:
    void nodeStateChanged(const QString &nodeId, const QString &state, const QString &message);
    void nodePreviewUpdated(const QString &documentId, const QString &nodeId);
    void runtimeDiagnostic(const QVariantMap &diagnostic);
    void executionFinished(const QStringList &executionOrder);
    void executionError(const QString &errorMessage);
    void executionCanceled();

private:
    bool isCanceled() const;
    void setWorkerNodeState(const QString &nodeId, const QString &state, const QString &message = QString());
    void setSkippedFrom(const QStringList &executionOrder, int startIndex, const QString &message);
    QStringList allNodeIds() const;
    NodeData nodeById(const QString &id) const;
    ConnectionData findInputConnection(const QString &toNodeId, int toPortIndex) const;
    QString cacheKeyForNode(const NodeData &node, const QStringList &inputSignatures) const;
    QString outputSignature(const QString &cacheKey, int outputIndex) const;
    bool nodeCanUseCache(const NodeData &node) const;
    void emitCacheDiagnostic(const QString &code, const NodeData &node, const QString &message);

    ExecutionPlan m_plan;
    std::shared_ptr<std::atomic_bool> m_cancelFlag;
    ExecutionCache *m_cache = nullptr;
    PythonBackendSession *m_pythonSession = nullptr;
    QString m_documentId;
    WorkerDataBus m_dataBus;
};

#endif // LOCALEXECUTIONWORKER_H
