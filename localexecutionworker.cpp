#include "localexecutionworker.h"

#include "datatyperegistry.h"
#include "localcppbackend.h"
#include "nodeexecutionbackend.h"
#include "previewimageprovider.h"
#include "pythonbackendsession.h"
#include "runtimecontract.h"
#include "workspacepaths.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QDebug>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonValue>
#include <QVariantList>
#include <QVariantMap>

#include <utility>

extern PreviewImageProvider *g_imageProvider;

namespace {

QString portType(const QVariantList &ports, int index)
{
    if (index < 0 || index >= ports.size()) {
        return QString();
    }

    const QVariantMap port = ports[index].toMap();
    return port.value("type").toString();
}

QString portLabel(const QVariantList &ports, int index)
{
    if (index < 0 || index >= ports.size()) {
        return QString::number(index);
    }

    const QVariantMap port = ports[index].toMap();
    const QString name = port.value("name").toString();
    return name.isEmpty() ? QString::number(index) : name;
}

QJsonObject fileMetadataForValue(const QVariant &value)
{
    QJsonObject metadata;
    if (!value.canConvert<QString>()) {
        return metadata;
    }

    const QString path = WorkspacePaths::cleanPath(value.toString());
    if (path.isEmpty()) {
        return metadata;
    }

    const QFileInfo fileInfo(WorkspacePaths::resolvePath(path));
    if (!fileInfo.exists() || !fileInfo.isFile()) {
        return metadata;
    }

    metadata["path"] = fileInfo.absoluteFilePath();
    metadata["size"] = QString::number(fileInfo.size());
    metadata["lastModifiedUtc"] = fileInfo.lastModified().toUTC().toString(Qt::ISODateWithMs);
    return metadata;
}

QJsonArray paramsToSignatureJson(const QVariantList &params)
{
    QJsonArray paramsJson;
    for (const QVariant &param : params) {
        const QVariantMap paramMap = param.toMap();
        const QVariant value = paramMap.value("value");

        QJsonObject paramJson;
        paramJson["name"] = paramMap.value("name").toString();
        paramJson["type"] = paramMap.value("type").toString();
        paramJson["value"] = QJsonValue::fromVariant(value);

        const QJsonObject fileMetadata = fileMetadataForValue(value);
        if (!fileMetadata.isEmpty()) {
            paramJson["file"] = fileMetadata;
        }

        paramsJson.append(paramJson);
    }
    return paramsJson;
}

QJsonArray portsToSignatureJson(const QVariantList &ports)
{
    QJsonArray portsJson;
    for (const QVariant &port : ports) {
        const QVariantMap portMap = port.toMap();

        QJsonObject portJson;
        portJson["name"] = portMap.value("name").toString();
        portJson["type"] = portMap.value("type").toString();
        portsJson.append(portJson);
    }
    return portsJson;
}

QString hashJson(const QJsonObject &object)
{
    return QString::fromLatin1(QCryptographicHash::hash(QJsonDocument(object).toJson(QJsonDocument::Compact),
                                                       QCryptographicHash::Sha256)
                                   .toHex());
}

void refreshPreview(const QString &documentId,
                    const NodeData &node,
                    const RuntimeValueList &outputValues,
                    const RuntimeValueList &inputValues = RuntimeValueList())
{
    if (!node.runtime.value("preview").toBool() || !g_imageProvider) {
        return;
    }

    for (const RuntimeValue &value : outputValues) {
        const QImage image = value.imageValue();
        if (!image.isNull()) {
            g_imageProvider->setImage(documentId, node.id, image);
            return;
        }
    }

    for (const RuntimeValue &value : inputValues) {
        const QImage image = value.imageValue();
        if (!image.isNull()) {
            g_imageProvider->setImage(documentId, node.id, image);
            return;
        }
    }
}

} // namespace

LocalExecutionWorker::LocalExecutionWorker(const ExecutionPlan &plan,
                                           std::shared_ptr<std::atomic_bool> cancelFlag,
                                           ExecutionCache *cache,
                                           PythonBackendSession *pythonSession,
                                           const QString &documentId,
                                           QObject *parent)
    : QObject(parent)
    , m_plan(plan)
    , m_cancelFlag(std::move(cancelFlag))
    , m_cache(cache)
    , m_pythonSession(pythonSession)
    , m_documentId(documentId.trimmed().isEmpty() ? QStringLiteral("tab_default") : documentId.trimmed())
{
}

void LocalExecutionWorker::run()
{
    const QStringList nodeIds = allNodeIds();

    if (isCanceled()) {
        emit executionCanceled();
        return;
    }

    for (const QString &nodeId : nodeIds) {
        if (m_plan.activeNodeIds.contains(nodeId)) {
            setWorkerNodeState(nodeId, "queued");
        } else {
            setWorkerNodeState(nodeId, "skipped", "No dependency path to an output node");
        }
    }

    qDebug() << "========== Start workflow execution ==========";

    LocalCppBackend localCppBackend;
    PythonBackendProxy pythonBackend(m_pythonSession, m_cancelFlag);

    for (int nodeIndex = 0; nodeIndex < m_plan.executionOrder.size(); ++nodeIndex) {
        const QString nodeId = m_plan.executionOrder[nodeIndex];
        if (isCanceled()) {
            setSkippedFrom(m_plan.executionOrder, nodeIndex, "Canceled");
            emit executionCanceled();
            return;
        }

        const NodeData node = nodeById(nodeId);
        qDebug() << "--> Executing node:" << node.title << "(" << nodeId << ")";
        setWorkerNodeState(nodeId, "running");

        RuntimeValueList inData;
        QStringList inputSignatures;
        for (int i = 0; i < node.inputs.size(); ++i) {
            const ConnectionData conn = findInputConnection(nodeId, i);
            if (conn.id.isEmpty()) {
                const QVariantMap input = node.inputs[i].toMap();
                const QString inputName = input.value("name").toString();
                const QString message = QString("Input not connected: %1").arg(inputName.isEmpty() ? QString::number(i) : inputName);
                setWorkerNodeState(nodeId, "failed", message);
                emit executionError(message);
                return;
            }

            const QString busKey = QString("%1_OUT_%2").arg(conn.fromNodeId).arg(conn.fromPortIndex);
            const RuntimeValue value = m_dataBus.getValue(busKey);
            if (!value.isValid()) {
                const QString message = QString("Missing input data from %1").arg(conn.fromNodeId);
                setWorkerNodeState(nodeId, "failed", message);
                emit executionError(message);
                return;
            }

            const QString expectedInputType = portType(node.inputs, i);
            if (!DataTypeRegistry::canConnectTypes(value.type(), expectedInputType)) {
                const QString message = QString("Runtime input type mismatch: %1.%2 expected %3, got %4.")
                                            .arg(node.title, portLabel(node.inputs, i), expectedInputType, value.type());
                setWorkerNodeState(nodeId, "failed", message);
                emit executionError(message);
                return;
            }

            inData.append(value);
            inputSignatures.append(m_dataBus.getSignature(busKey));
        }

        const QString backendId = RuntimeContract::backendId(node);
        NodeExecutionBackend *backend = nullptr;
        if (backendId == localCppBackend.backendId()) {
            backend = &localCppBackend;
        } else if (backendId == pythonBackend.backendId()) {
            backend = &pythonBackend;
        }

        if (!backend) {
            const QString message = QString("Runtime backend is not available: %1").arg(backendId);
            setWorkerNodeState(nodeId, "failed", message);
            emit executionError(message);
            return;
        }

        if (!backend->canExecute(node)) {
            const QString message = QString("Backend %1 cannot execute node: %2").arg(backendId, node.title);
            setWorkerNodeState(nodeId, "failed", message);
            emit executionError(message);
            return;
        }

        const QString cacheKey = cacheKeyForNode(node, inputSignatures);
        const bool cacheable = nodeCanUseCache(node);
        ExecutionCacheEntry cacheEntry;
        if (cacheable && m_cache && m_cache->find(cacheKey, &cacheEntry)) {
            if (cacheEntry.values.size() == node.outputs.size()
                && cacheEntry.outputSignatures.size() == node.outputs.size()) {
                for (int i = 0; i < cacheEntry.values.size(); ++i) {
                    const QString busKey = QString("%1_OUT_%2").arg(nodeId).arg(i);
                    m_dataBus.setValue(busKey, cacheEntry.values[i], cacheEntry.outputSignatures[i]);
                }
                refreshPreview(m_documentId, node, cacheEntry.values);
                emit nodePreviewUpdated(m_documentId, nodeId);
                emitCacheDiagnostic("cache_hit", node, QString("Cache hit: %1").arg(node.title));
                setWorkerNodeState(nodeId, "cached", "Reused cached result");
                continue;
            }
        }

        if (cacheable) {
            emitCacheDiagnostic("cache_miss", node, QString("Cache miss: %1").arg(node.title));
        }
        const RuntimeResult result = backend->execute(node, inData);
        if (isCanceled()) {
            setSkippedFrom(m_plan.executionOrder, nodeIndex, "Canceled");
            emit executionCanceled();
            return;
        }
        if (!result.isOk()) {
            const QString message = result.errorMessage().isEmpty()
                ? QString("Node execution failed: %1").arg(node.title)
                : result.errorMessage();
            setWorkerNodeState(nodeId, "failed", message);
            emit executionError(message);
            return;
        }

        const RuntimeValueList outData = result.values();
        const int expectedOutputs = node.outputs.size();
        if (outData.size() != expectedOutputs) {
            const QString message = QString("Executor output mismatch: %1 expected %2 output(s), got %3.")
                                        .arg(node.title)
                                        .arg(expectedOutputs)
                                        .arg(outData.size());
            setWorkerNodeState(nodeId, "failed", message);
            emit executionError(message);
            return;
        }

        QStringList outputSignatures;
        RuntimeValueList checkedOutputs;
        for (int i = 0; i < expectedOutputs; ++i) {
            const RuntimeValue value = outData[i];
            if (!value.isValid()) {
                const QString message = QString("Executor returned invalid output: %1[%2].").arg(node.title).arg(i);
                setWorkerNodeState(nodeId, "failed", message);
                emit executionError(message);
                return;
            }

            const QString expectedOutputType = portType(node.outputs, i);
            if (!DataTypeRegistry::canConnectTypes(value.type(), expectedOutputType)) {
                const QString message = QString("Runtime output type mismatch: %1.%2 expected %3, got %4.")
                                            .arg(node.title, portLabel(node.outputs, i), expectedOutputType, value.type());
                setWorkerNodeState(nodeId, "failed", message);
                emit executionError(message);
                return;
            }

            const QString busKey = QString("%1_OUT_%2").arg(nodeId).arg(i);
            const QString signature = outputSignature(cacheKey, i);
            m_dataBus.setValue(busKey, value, signature);
            checkedOutputs.append(value);
            outputSignatures.append(signature);
        }

        if (cacheable && m_cache) {
            m_cache->store(cacheKey, {checkedOutputs, outputSignatures});
        }

        refreshPreview(m_documentId, node, checkedOutputs, inData);
        emit nodePreviewUpdated(m_documentId, nodeId);
        setWorkerNodeState(nodeId, "success");
    }

    qDebug() << "========== Workflow execution finished ==========";
    emit executionFinished(m_plan.executionOrder);
}

bool LocalExecutionWorker::isCanceled() const
{
    return m_cancelFlag && m_cancelFlag->load();
}

void LocalExecutionWorker::setWorkerNodeState(const QString &nodeId, const QString &state, const QString &message)
{
    emit nodeStateChanged(nodeId, state, message);
}

void LocalExecutionWorker::setSkippedFrom(const QStringList &executionOrder, int startIndex, const QString &message)
{
    for (int i = startIndex; i < executionOrder.size(); ++i) {
        setWorkerNodeState(executionOrder[i], "skipped", message);
    }
}

QStringList LocalExecutionWorker::allNodeIds() const
{
    QStringList ids;
    for (const NodeData &node : m_plan.snapshot.nodes) {
        ids.append(node.id);
    }
    return ids;
}

NodeData LocalExecutionWorker::nodeById(const QString &id) const
{
    for (const NodeData &node : m_plan.snapshot.nodes) {
        if (node.id == id) {
            return node;
        }
    }
    return NodeData();
}

ConnectionData LocalExecutionWorker::findInputConnection(const QString &toNodeId, int toPortIndex) const
{
    for (const ConnectionData &conn : m_plan.snapshot.connections) {
        if (conn.toNodeId == toNodeId && conn.toPortIndex == toPortIndex) {
            return conn;
        }
    }
    return ConnectionData();
}

QString LocalExecutionWorker::cacheKeyForNode(const NodeData &node, const QStringList &inputSignatures) const
{
    QJsonArray inputsJson;
    for (const QString &signature : inputSignatures) {
        inputsJson.append(signature);
    }

    QJsonObject keyObject;
    keyObject["nodeType"] = node.type;
    keyObject["backend"] = RuntimeContract::backendId(node);
    keyObject["executor"] = RuntimeContract::executorId(node);
    keyObject["params"] = paramsToSignatureJson(node.params);
    keyObject["runtime"] = QJsonObject::fromVariantMap(node.runtime);
    keyObject["inputs"] = inputsJson;
    keyObject["inputPorts"] = portsToSignatureJson(node.inputs);
    keyObject["outputPorts"] = portsToSignatureJson(node.outputs);
    return hashJson(keyObject);
}

QString LocalExecutionWorker::outputSignature(const QString &cacheKey, int outputIndex) const
{
    QJsonObject outputObject;
    outputObject["node"] = cacheKey;
    outputObject["output"] = outputIndex;
    return hashJson(outputObject);
}

bool LocalExecutionWorker::nodeCanUseCache(const NodeData &node) const
{
    if (node.outputs.isEmpty()) {
        return false;
    }

    if (node.runtime.value("sideEffect").toBool()) {
        return false;
    }

    const QVariant cacheFlag = node.runtime.value("cache");
    return !cacheFlag.isValid() || cacheFlag.toBool();
}

void LocalExecutionWorker::emitCacheDiagnostic(const QString &code, const NodeData &node, const QString &message)
{
    QVariantMap diagnostic;
    diagnostic["source"] = "Cache";
    diagnostic["severity"] = "info";
    diagnostic["code"] = code;
    diagnostic["nodeId"] = node.id;
    diagnostic["nodeType"] = node.type;
    diagnostic["message"] = message;
    emit runtimeDiagnostic(diagnostic);
}
