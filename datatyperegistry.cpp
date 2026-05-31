#include "datatyperegistry.h"

namespace {

DataTypeDefinition makeType(const QString &id,
                            const QString &title,
                            const QString &color,
                            const QStringList &compatibleTypes = QStringList())
{
    return {id, title, color, compatibleTypes};
}

} // namespace

QVariantMap DataTypeDefinition::toVariantMap() const
{
    QVariantMap map;
    map["id"] = id;
    map["title"] = title;
    map["color"] = color;
    map["compatibleTypes"] = compatibleTypes;
    return map;
}

DataTypeRegistry::DataTypeRegistry(QObject *parent)
    : QObject(parent)
{
}

QVariantList DataTypeRegistry::getDataTypes() const
{
    QVariantList types;
    const QHash<QString, DataTypeDefinition> &defs = definitions();
    const QStringList ids = typeIds();
    for (const QString &id : ids) {
        types.append(defs.value(id).toVariantMap());
    }
    return types;
}

QVariantMap DataTypeRegistry::getDataType(const QString &typeId) const
{
    const QString normalizedType = normalizeTypeId(typeId);
    if (!definitions().contains(normalizedType)) {
        return {};
    }
    return definitions().value(normalizedType).toVariantMap();
}

bool DataTypeRegistry::hasDataType(const QString &typeId) const
{
    return isKnownType(typeId);
}

bool DataTypeRegistry::canConnect(const QString &sourceType, const QString &targetType) const
{
    return canConnectTypes(sourceType, targetType);
}

QString DataTypeRegistry::colorForType(const QString &typeId) const
{
    return typeColor(typeId);
}

QString DataTypeRegistry::anyTypeId()
{
    return QStringLiteral("ANY");
}

QString DataTypeRegistry::defaultColor()
{
    return QStringLiteral("#ffffff");
}

bool DataTypeRegistry::isKnownType(const QString &typeId)
{
    return definitions().contains(normalizeTypeId(typeId));
}

bool DataTypeRegistry::canConnectTypes(const QString &sourceType, const QString &targetType)
{
    const QString source = normalizeTypeId(sourceType);
    const QString target = normalizeTypeId(targetType);

    if (source.isEmpty() || target.isEmpty()) {
        return false;
    }

    if (source == anyTypeId() || target == anyTypeId()) {
        return true;
    }

    const QHash<QString, DataTypeDefinition> &defs = definitions();
    if (!defs.contains(source) || !defs.contains(target)) {
        return false;
    }

    if (source == target) {
        return true;
    }

    return defs.value(source).compatibleTypes.contains(target)
        || defs.value(target).compatibleTypes.contains(source);
}

QString DataTypeRegistry::typeColor(const QString &typeId)
{
    const QString normalizedType = normalizeTypeId(typeId);
    return definitions().contains(normalizedType)
        ? definitions().value(normalizedType).color
        : defaultColor();
}

QStringList DataTypeRegistry::typeIds()
{
    return {
        "ANY",
        "IMAGE",
        "MASK",
        "LATENT",
        "CONDITIONING",
        "MODEL",
        "VISION_MODEL",
        "CLIP",
        "VAE",
        "CONTROL_NET",
        "DETECTION_LIST",
        "SEGMENTATION",
        "MASK_LIST",
        "POSE_KEYPOINTS",
        "TEXT_RESULT",
        "EMBEDDING",
        "NUMBER",
        "STRING",
        "BOOLEAN"
    };
}

const QHash<QString, DataTypeDefinition> &DataTypeRegistry::definitions()
{
    static const QHash<QString, DataTypeDefinition> defs = {
        {"ANY", makeType("ANY", "Any", "#ffffff")},
        {"IMAGE", makeType("IMAGE", "Image", "#ff6b6b")},
        {"MASK", makeType("MASK", "Mask", "#9ca3af")},
        {"LATENT", makeType("LATENT", "Latent", "#a78bfa")},
        {"CONDITIONING", makeType("CONDITIONING", "Conditioning", "#fbbf24")},
        {"MODEL", makeType("MODEL", "Model", "#34d399")},
        {"VISION_MODEL", makeType("VISION_MODEL", "Vision Model", "#2dd4bf")},
        {"CLIP", makeType("CLIP", "CLIP", "#60a5fa")},
        {"VAE", makeType("VAE", "VAE", "#f472b6")},
        {"CONTROL_NET", makeType("CONTROL_NET", "ControlNet", "#fb7185")},
        {"DETECTION_LIST", makeType("DETECTION_LIST", "Detections", "#38bdf8")},
        {"SEGMENTATION", makeType("SEGMENTATION", "Segmentation", "#22c55e")},
        {"MASK_LIST", makeType("MASK_LIST", "Mask List", "#86efac")},
        {"POSE_KEYPOINTS", makeType("POSE_KEYPOINTS", "Pose Keypoints", "#f97316")},
        {"TEXT_RESULT", makeType("TEXT_RESULT", "Text Result", "#c084fc", {QStringLiteral("STRING")})},
        {"EMBEDDING", makeType("EMBEDDING", "Embedding", "#14b8a6")},
        {"NUMBER", makeType("NUMBER", "Number", "#e5e7eb")},
        {"STRING", makeType("STRING", "String", "#d1d5db")},
        {"BOOLEAN", makeType("BOOLEAN", "Boolean", "#93c5fd")}
    };
    return defs;
}

QString DataTypeRegistry::normalizeTypeId(const QString &typeId)
{
    return typeId.trimmed();
}
