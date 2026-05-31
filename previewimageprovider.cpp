#include "previewimageprovider.h"

PreviewImageProvider::PreviewImageProvider()
    : QQuickImageProvider(QQuickImageProvider::Image)
{
}

QString PreviewImageProvider::imageKey(const QString &documentId, const QString &nodeId)
{
    const QString cleanDocumentId = documentId.trimmed();
    return cleanDocumentId.isEmpty() ? nodeId : QString("%1/%2").arg(cleanDocumentId, nodeId);
}

QImage PreviewImageProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
    QMutexLocker locker(&m_mutex);

    // 【关键修复 1】：手动砍掉 QML 传来的防缓存时间戳参数 "?t=..."
    QString cleanId = id;
    int questionIdx = cleanId.indexOf('?');
    if (questionIdx >= 0) {
        cleanId = cleanId.left(questionIdx);
    }

    // 使用干净的 ID 去哈希表里取图
    QImage img = m_images.value(cleanId);

    // 【关键修复 2】：如果该节点确实没有往仓库里存图（如 Load/Save 节点），直接返回空图像
    // 这样 QML 端的 previewImg.status 就会是 Null/Error，从而完美隐藏下方画框！
    if (img.isNull()) {
        return QImage();
    }

    if (size) {
        *size = img.size();
    }

    // 按 QML 要求的缩放尺寸平滑返回
    if (requestedSize.width() > 0 && requestedSize.height() > 0) {
        img = img.scaled(requestedSize.width(), requestedSize.height(), Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }

    return img;
}

void PreviewImageProvider::setImage(const QString &nodeId, const QImage &image)
{
    QMutexLocker locker(&m_mutex);
    m_images[nodeId] = image;
}

void PreviewImageProvider::setImage(const QString &documentId, const QString &nodeId, const QImage &image)
{
    QMutexLocker locker(&m_mutex);
    m_images[imageKey(documentId, nodeId)] = image;
}

bool PreviewImageProvider::hasImage(const QString &documentId, const QString &nodeId) const
{
    QMutexLocker locker(&m_mutex);
    return m_images.contains(imageKey(documentId, nodeId));
}

void PreviewImageProvider::clearDocument(const QString &documentId)
{
    const QString cleanDocumentId = documentId.trimmed();
    if (cleanDocumentId.isEmpty()) {
        return;
    }

    QMutexLocker locker(&m_mutex);
    const QString prefix = cleanDocumentId + '/';
    for (auto it = m_images.begin(); it != m_images.end();) {
        if (it.key().startsWith(prefix)) {
            it = m_images.erase(it);
        } else {
            ++it;
        }
    }
}

void PreviewImageProvider::clearAll()
{
    QMutexLocker locker(&m_mutex);
    m_images.clear();
}
