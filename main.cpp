#include <QCoreApplication>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickStyle>
#include <QSurfaceFormat>       // 引入表面格式设置头文件

#include <QFile>
#include <QDebug>
#include <QDirIterator>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcessEnvironment>
#include <QVariantMap>

// #include "cameracontrol.h"
#include "nodemodel.h"
#include "connectionmodel.h"
#include "workflowmanager.h"
#include "workflowdocumentmanager.h"
#include "graphexecutor.h"
#include "noderegistry.h"
#include "datatyperegistry.h"
#include "modelresourcecatalog.h"
#include "workflowtemplatecatalog.h"

#include "previewimageprovider.h"

#include <memory>

// Shared preview provider used by local C++ executors.
PreviewImageProvider *g_imageProvider = nullptr;

#ifndef SIZ_PROJECT_SOURCE_DIR
#define SIZ_PROJECT_SOURCE_DIR ""
#endif

namespace {

QString projectRoot()
{
    const QString configuredRoot = QStringLiteral(SIZ_PROJECT_SOURCE_DIR);
    return configuredRoot.isEmpty() ? QDir::currentPath() : configuredRoot;
}

int boundedMsaaSamples(int samples)
{
    return qBound(0, samples, 16);
}

int configuredMsaaSamples()
{
    constexpr int DefaultMsaaSamples = 4;

    bool ok = false;
    const QString envValue = QProcessEnvironment::systemEnvironment().value("SIZ_MSAA_SAMPLES").trimmed();
    if (!envValue.isEmpty()) {
        const int samples = envValue.toInt(&ok);
        if (ok) {
            return boundedMsaaSamples(samples);
        }
    }

    QFile configFile(QDir(projectRoot()).filePath("settings/runtime.json"));
    if (configFile.open(QIODevice::ReadOnly)) {
        const QJsonDocument document = QJsonDocument::fromJson(configFile.readAll());
        const QJsonObject ui = document.object().value("ui").toObject();
        if (ui.contains("msaaSamples")) {
            const int samples = ui.value("msaaSamples").toInt(DefaultMsaaSamples);
            return boundedMsaaSamples(samples);
        }
    }

    return DefaultMsaaSamples;
}

} // namespace


int main(int argc, char *argv[])
{
    // Must be configured before QGuiApplication is created.
    QSurfaceFormat format;
    format.setSamples(configuredMsaaSamples());
    QSurfaceFormat::setDefaultFormat(format);

    QGuiApplication app(argc, argv);
    QCoreApplication::setOrganizationName(QStringLiteral("Sizector"));
    QCoreApplication::setApplicationName(QStringLiteral("SizectorCameraProject2"));


    // 强制使用 Fusion 风格，避免原生控件样式限制
    QQuickStyle::setStyle("Fusion");


    // auto *cameraS = new CameraControl(&app);

    auto cppDataTypeRegistry = std::make_unique<DataTypeRegistry>();
    auto cppNodeRegistry = std::make_unique<NodeSchemaRegistry>();
    auto cppModelResourceCatalog = std::make_unique<ModelResourceCatalog>(projectRoot());
    auto cppWorkflowTemplateCatalog = std::make_unique<WorkflowTemplateCatalog>(projectRoot());
    auto cppDocumentManager = std::make_unique<WorkflowDocumentManager>(cppNodeRegistry.get());

    QQmlEngine::setObjectOwnership(cppDataTypeRegistry.get(), QQmlEngine::CppOwnership);
    QQmlEngine::setObjectOwnership(cppNodeRegistry.get(), QQmlEngine::CppOwnership);
    QQmlEngine::setObjectOwnership(cppModelResourceCatalog.get(), QQmlEngine::CppOwnership);
    QQmlEngine::setObjectOwnership(cppWorkflowTemplateCatalog.get(), QQmlEngine::CppOwnership);
    QQmlEngine::setObjectOwnership(cppDocumentManager.get(), QQmlEngine::CppOwnership);

    int exitCode = 0;
    {
    QQmlApplicationEngine engine;

    // engine.rootContext()->setContextProperty("cameraS", cameraS);
    engine.rootContext()->setContextProperty("CppDataTypeRegistry", cppDataTypeRegistry.get());
    engine.rootContext()->setContextProperty("CppNodeRegistry", cppNodeRegistry.get());
    engine.rootContext()->setContextProperty("CppModelResourceCatalog", cppModelResourceCatalog.get());
    engine.rootContext()->setContextProperty("CppWorkflowTemplateCatalog", cppWorkflowTemplateCatalog.get());
    engine.rootContext()->setContextProperty("CppDocumentManager", cppDocumentManager.get());
    engine.rootContext()->setContextProperty("CppNodeModel", cppDocumentManager->currentNodeModel());
    engine.rootContext()->setContextProperty("CppConnectionModel", cppDocumentManager->currentConnectionModel());
    engine.rootContext()->setContextProperty("CppWorkflowManager", cppDocumentManager->currentWorkflowManager());
    engine.rootContext()->setContextProperty("CppGraphExecutor", cppDocumentManager->currentGraphExecutor());

    engine.setInitialProperties({
        {"documentManager", QVariant::fromValue(static_cast<QObject *>(cppDocumentManager.get()))},
        {"dataTypeRegistry", QVariant::fromValue(static_cast<QObject *>(cppDataTypeRegistry.get()))},
        {"nodeRegistry", QVariant::fromValue(static_cast<QObject *>(cppNodeRegistry.get()))},
        {"modelCatalog", QVariant::fromValue(static_cast<QObject *>(cppModelResourceCatalog.get()))},
        {"workflowTemplates", QVariant::fromValue(static_cast<QObject *>(cppWorkflowTemplateCatalog.get()))},
        {"nodeModel", QVariant::fromValue(cppDocumentManager->currentNodeModel())},
        {"connectionModel", QVariant::fromValue(cppDocumentManager->currentConnectionModel())},
        {"workflowManager", QVariant::fromValue(cppDocumentManager->currentWorkflowManager())},
        {"graphExecutor", QVariant::fromValue(cppDocumentManager->currentGraphExecutor())}
    });

    // 【新增】：实例化图像提供者，并以 "workflow" 为前缀注册到 QML 引擎
    g_imageProvider = new PreviewImageProvider();
    engine.addImageProvider(QLatin1String("workflow"), g_imageProvider);

    // const QUrl url(QStringLiteral("qrc:/sizectorcameraproject2/main.qml"));
    // 解决QTP0001报错必须修改的地方
    const QUrl url(QStringLiteral("qrc:/qt/qml/sizectorcameraproject2/main.qml"));
    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreated,
        &app,
        [url](QObject *obj, const QUrl &objUrl) {
            if (!obj && url == objUrl)
                QCoreApplication::exit(-1);
        },
        Qt::QueuedConnection);
    engine.load(url);

    exitCode = app.exec();
    cppDocumentManager->shutdownRuntimes();
    g_imageProvider = nullptr;
    }

    return exitCode;
}
