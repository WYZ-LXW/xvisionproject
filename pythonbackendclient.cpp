#include "pythonbackendclient.h"

#include "runtimecontract.h"
#include "workspacepaths.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QProcessEnvironment>
#include <QStringList>
#include <QtGlobal>
#include <QVariantList>

#include <utility>

#ifndef SIZ_PROJECT_SOURCE_DIR
#define SIZ_PROJECT_SOURCE_DIR ""
#endif

namespace {

QString projectRoot()
{
    const QString configuredRoot = QStringLiteral(SIZ_PROJECT_SOURCE_DIR);
    return configuredRoot.isEmpty() ? QDir::currentPath() : configuredRoot;
}

QString runtimeConfigPath()
{
    return QDir(projectRoot()).filePath("settings/runtime.json");
}

bool isJsonFriendlyPayload(const QVariant &payload)
{
    return payload.canConvert<QVariantMap>()
        || payload.canConvert<QVariantList>()
        || payload.canConvert<QString>()
        || payload.canConvert<bool>()
        || payload.canConvert<int>()
        || payload.canConvert<qlonglong>()
        || payload.canConvert<double>();
}

} // namespace

PythonBackendClient::PythonBackendClient()
{
    m_process.setProcessChannelMode(QProcess::SeparateChannels);
    m_process.setWorkingDirectory(projectRoot());
}

PythonBackendClient::~PythonBackendClient()
{
    stopProcess();
}

QString PythonBackendClient::backendId() const
{
    return QStringLiteral("python");
}

bool PythonBackendClient::canExecute(const NodeData &node) const
{
    return RuntimeContract::backendId(node) == backendId();
}

void PythonBackendClient::setDiagnosticSink(std::function<void(const QVariantMap &)> sink)
{
    m_diagnosticSink = sink;
}

void PythonBackendClient::setCancelFlag(std::shared_ptr<std::atomic_bool> cancelFlag)
{
    m_cancelFlag = std::move(cancelFlag);
}

void PythonBackendClient::stop()
{
    stopProcess();
}

RuntimeResult PythonBackendClient::execute(const NodeData &node, const RuntimeValueList &inputs)
{
    QString errorMessage;
    if (!ensureStarted(&errorMessage)) {
        return RuntimeResult::failure(errorMessage);
    }

    const QString requestId = QString("req_%1").arg(++m_requestCounter);

    QVariantList encodedInputs;
    for (int i = 0; i < inputs.size(); ++i) {
        QVariantMap inputMap;
        if (!encodeRuntimeValue(inputs[i], requestId, i, &inputMap, &errorMessage)) {
            return RuntimeResult::failure(errorMessage);
        }
        encodedInputs.append(inputMap);
    }

    QVariantMap request;
    request["id"] = requestId;
    request["method"] = "execute_node";
    request["node"] = nodeToProtocolMap(node);
    request["inputs"] = encodedInputs;

    const QByteArray payload = QJsonDocument(QJsonObject::fromVariantMap(request)).toJson(QJsonDocument::Compact) + '\n';
    if (m_process.write(payload) != payload.size() || !m_process.waitForBytesWritten(5000)) {
        return RuntimeResult::failure(QString("Failed to write request to Python backend: %1").arg(m_process.errorString()));
    }

    QByteArray line;
    while (readResponseLine(&line, &errorMessage)) {
        QJsonParseError parseError;
        const QJsonDocument responseDoc = QJsonDocument::fromJson(line, &parseError);
        if (parseError.error != QJsonParseError::NoError || !responseDoc.isObject()) {
            return RuntimeResult::failure(QString("Invalid Python backend response: %1").arg(parseError.errorString()));
        }

        const QVariantMap response = responseDoc.object().toVariantMap();
        if (handleBackendEvent(response)) {
            continue;
        }
        if (response.value("id").toString() != requestId) {
            continue;
        }
        return decodeResponse(response);
    }

    return RuntimeResult::failure(errorMessage);
}

QString PythonBackendClient::pythonExecutable(QString *source) const
{
    const QString envPython = qEnvironmentVariable("SIZ_PYTHON").trimmed();
    if (!envPython.isEmpty()) {
        if (source) {
            *source = "SIZ_PYTHON";
        }
        return envPython;
    }

    QFile configFile(runtimeConfigPath());
    if (configFile.open(QIODevice::ReadOnly)) {
        QJsonParseError parseError;
        const QJsonDocument document = QJsonDocument::fromJson(configFile.readAll(), &parseError);
        if (parseError.error == QJsonParseError::NoError && document.isObject()) {
            const QJsonObject root = document.object();
            const QJsonObject python = root.value("python").toObject();
            const QString executable = python.value("executable").toString().trimmed();
            if (!executable.isEmpty()) {
                if (source) {
                    *source = runtimeConfigPath();
                }
                return executable;
            }
        }
    }

    if (source) {
        *source = "PATH";
    }
    return QStringLiteral("python");
}

bool PythonBackendClient::ensureStarted(QString *errorMessage)
{
    if (m_process.state() != QProcess::NotRunning) {
        return true;
    }

    const QString scriptPath = QDir(projectRoot()).filePath("python_backend/flowgraph_backend/server.py");
    if (!QFileInfo::exists(scriptPath)) {
        *errorMessage = QString("Python backend server script was not found: %1").arg(scriptPath);
        return false;
    }

    m_stdoutBuffer.clear();
    QStringList arguments;
    arguments << QStringLiteral("-u") << scriptPath;
    QString executableSource;
    const QString executable = pythonExecutable(&executableSource);
    m_process.start(executable, arguments);
    if (!m_process.waitForStarted(5000)) {
        *errorMessage = QString("Failed to start Python backend with %1 from %2: %3")
                            .arg(executable, executableSource, m_process.errorString());
        return false;
    }

    return true;
}

QVariantMap PythonBackendClient::nodeToProtocolMap(const NodeData &node) const
{
    QVariantMap map;
    map["id"] = node.id;
    map["type"] = node.type;
    map["title"] = node.title;
    map["backend"] = RuntimeContract::backendId(node);
    map["executor"] = RuntimeContract::executorId(node);
    map["params"] = node.params;
    map["runtime"] = node.runtime;
    return map;
}

bool PythonBackendClient::encodeRuntimeValue(const RuntimeValue &value,
                                             const QString &requestId,
                                             int index,
                                             QVariantMap *out,
                                             QString *errorMessage) const
{
    out->clear();
    (*out)["type"] = value.type();

    if (value.type() == "IMAGE" && value.payload().canConvert<QImage>()) {
        const QImage image = value.imageValue();
        if (image.isNull()) {
            *errorMessage = "Python backend received an invalid IMAGE input.";
            return false;
        }

        const QString relativePath = QString("data/cache/python_backend/%1_input_%2.png").arg(requestId).arg(index);
        const QString resolvedPath = WorkspacePaths::resolvePath(relativePath);
        WorkspacePaths::ensureParentDirectory(resolvedPath);
        if (!image.save(resolvedPath)) {
            *errorMessage = QString("Failed to write IMAGE input artifact for Python backend: %1").arg(resolvedPath);
            return false;
        }

        QVariantMap payload;
        payload["path"] = relativePath;
        (*out)["payload"] = payload;
        return true;
    }

    const QVariant payload = value.payload();
    if (!isJsonFriendlyPayload(payload)) {
        *errorMessage = QString("Python backend cannot serialize inline payload for type %1 yet.").arg(value.type());
        return false;
    }

    (*out)["payload"] = payload;
    return true;
}

RuntimeResult PythonBackendClient::decodeResponse(const QVariantMap &response) const
{
    if (!response.value("ok").toBool()) {
        const QString message = response.value("error").toString();
        return RuntimeResult::failure(message.isEmpty() ? QStringLiteral("Python backend execution failed.") : message);
    }

    RuntimeValueList values;
    const QVariantList valueList = response.value("values").toList();
    for (int i = 0; i < valueList.size(); ++i) {
        const QVariantMap valueMap = valueList[i].toMap();
        RuntimeValue value;
        QString errorMessage;
        if (!decodeRuntimeValue(valueMap, &value, &errorMessage)) {
            return RuntimeResult::failure(errorMessage);
        }
        values.append(value);
    }

    return RuntimeResult::success(values);
}

bool PythonBackendClient::decodeRuntimeValue(const QVariantMap &valueMap, RuntimeValue *out, QString *errorMessage) const
{
    const QString type = valueMap.value("type").toString();
    if (type.isEmpty()) {
        *errorMessage = "Python backend returned a value without a type.";
        return false;
    }

    const QVariant payload = valueMap.value("payload");
    if (type == "IMAGE") {
        const QVariantMap payloadMap = payload.toMap();
        const QString path = payloadMap.value("path").toString();
        if (!path.isEmpty()) {
            const QString resolvedPath = WorkspacePaths::resolvePath(path);
            QImage image;
            if (!image.load(resolvedPath)) {
                *errorMessage = QString("Failed to load IMAGE artifact returned by Python backend: %1").arg(resolvedPath);
                return false;
            }
            *out = RuntimeValue::image(image, type);
            return true;
        }
    }

    *out = RuntimeValue(type, payload);
    if (!out->isValid()) {
        *errorMessage = QString("Python backend returned an invalid %1 value.").arg(type);
        return false;
    }
    return true;
}

bool PythonBackendClient::readResponseLine(QByteArray *line, QString *errorMessage)
{
    QElapsedTimer timer;
    if (m_responseTimeoutMs > 0) {
        timer.start();
    }

    while (m_responseTimeoutMs <= 0 || timer.elapsed() < m_responseTimeoutMs) {
        if (m_cancelFlag && m_cancelFlag->load()) {
            stopProcess();
            *errorMessage = "Python backend execution canceled.";
            return false;
        }

        const int newlineIndex = m_stdoutBuffer.indexOf('\n');
        if (newlineIndex >= 0) {
            *line = m_stdoutBuffer.left(newlineIndex).trimmed();
            m_stdoutBuffer.remove(0, newlineIndex + 1);
            return true;
        }

        if (m_process.state() == QProcess::NotRunning) {
            const QString stderrText = QString::fromUtf8(m_process.readAllStandardError()).trimmed();
            *errorMessage = stderrText.isEmpty()
                ? QString("Python backend stopped unexpectedly: %1").arg(m_process.errorString())
                : stderrText;
            return false;
        }

        if (!m_process.waitForReadyRead(1000)) {
            continue;
        }
        m_stdoutBuffer += m_process.readAllStandardOutput();
    }

    stopProcess();
    *errorMessage = "Timed out waiting for Python backend response.";
    return false;
}

bool PythonBackendClient::handleBackendEvent(const QVariantMap &event)
{
    if (event.value("event").toString() != "runtime") {
        return false;
    }

    if (m_diagnosticSink) {
        QVariantMap diagnostic = event;
        diagnostic["source"] = "Python";
        m_diagnosticSink(diagnostic);
    }
    return true;
}

void PythonBackendClient::stopProcess()
{
    if (m_process.state() == QProcess::NotRunning) {
        return;
    }

    m_process.closeWriteChannel();
    if (!m_process.waitForFinished(1000)) {
        m_process.kill();
        m_process.waitForFinished(1000);
    }
}

