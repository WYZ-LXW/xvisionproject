#ifndef GRAPHRUNTIME_H
#define GRAPHRUNTIME_H

#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

class GraphRuntime : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool running READ isRunning NOTIFY runningChanged)
public:
    explicit GraphRuntime(QObject *parent = nullptr)
        : QObject(parent)
    {
    }

    Q_INVOKABLE virtual void executeGraph() = 0;
    Q_INVOKABLE virtual void cancelExecution() {}
    virtual bool isRunning() const { return false; }

signals:
    void runningChanged();
    void executionStarted();
    void executionFinished(const QStringList &executionOrder);
    void executionError(const QString &errorMessage);
    void executionValidationFailed(const QVariantList &issues);
    void executionCanceled();
    void nodeStateChanged(const QString &nodeId, const QString &state, const QString &message);
    void nodePreviewUpdated(const QString &documentId, const QString &nodeId);
    void runtimeDiagnostic(const QVariantMap &diagnostic);
};

#endif // GRAPHRUNTIME_H
