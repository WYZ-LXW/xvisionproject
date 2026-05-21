#ifndef EXECUTORHELPERS_H
#define EXECUTORHELPERS_H

#include "../nodemodel.h"
#include "../previewimageprovider.h"
#include "../runtimevalue.h"
#include "../workspacepaths.h"

#include <QImage>
#include <QVariantList>
#include <QVariantMap>
#include <QtGlobal>

extern PreviewImageProvider *g_imageProvider;

inline QVariantMap findParam(const NodeData &node, const QString &name)
{
    for (const QVariant &param : node.params) {
        const QVariantMap map = param.toMap();
        if (map.value("name").toString() == name) {
            return map;
        }
    }
    return {};
}

inline QString normalizeOutputPath(QString path)
{
    path = WorkspacePaths::cleanPath(path);

    const QString oldSuffix = "sizectorcameraproject2/data/output/output.png";
    if (path.replace('\\', '/').endsWith(oldSuffix, Qt::CaseInsensitive)) {
        path = "data/output/output.png";
    }

    const QString resolvedPath = WorkspacePaths::resolvePath(path);
    WorkspacePaths::ensureParentDirectory(resolvedPath);
    return resolvedPath;
}

inline int intParam(const NodeData &node, const QString &name, int fallback, int minValue, int maxValue)
{
    bool ok = false;
    const int value = findParam(node, name).value("value").toInt(&ok);
    return ok ? qBound(minValue, value, maxValue) : fallback;
}

inline double doubleParam(const NodeData &node, const QString &name, double fallback, double minValue, double maxValue)
{
    bool ok = false;
    const double value = findParam(node, name).value("value").toDouble(&ok);
    return ok ? qBound(minValue, value, maxValue) : fallback;
}

inline int enumParam(const NodeData &node, const QString &name, int fallback)
{
    bool ok = false;
    const int value = findParam(node, name).value("value").toInt(&ok);
    return ok ? value : fallback;
}

inline bool previewEnabled(const NodeData &node)
{
    return node.runtime.value("preview").toBool();
}

inline QImage imageInput(const RuntimeValueList &inData, int index)
{
    if (index < 0 || index >= inData.size()) {
        return {};
    }
    return inData[index].imageValue();
}

inline void setPreviewImage(const NodeData &node, const QImage &image)
{
    if (previewEnabled(node) && g_imageProvider) {
        g_imageProvider->setImage(node.id, image);
    }
}

inline RuntimeResult runtimeOk(const RuntimeValueList &values = RuntimeValueList())
{
    return RuntimeResult::success(values);
}

inline RuntimeResult runtimeError(const QString &message)
{
    return RuntimeResult::failure(message);
}

inline RuntimeResult imageOutput(const NodeData &node, const QImage &image, const QString &type = QStringLiteral("IMAGE"))
{
    setPreviewImage(node, image);
    return RuntimeResult::success({RuntimeValue::image(image, type)});
}

inline RuntimeValue runtimeToken(const QString &type, const NodeData &node)
{
    QVariantMap token;
    token["nodeId"] = node.id;
    token["nodeType"] = node.type;
    return RuntimeValue::token(type, token);
}

#endif // EXECUTORHELPERS_H
