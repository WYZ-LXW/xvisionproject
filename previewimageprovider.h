#ifndef PREVIEWIMAGEPROVIDER_H
#define PREVIEWIMAGEPROVIDER_H

#include <QQuickImageProvider>
#include <QHash>
#include <QImage>
#include <QMutex>

// ── 专门提供给 QML 极速读取 C++ 内存大图的 Provider ──
class PreviewImageProvider : public QQuickImageProvider
{
public:
    PreviewImageProvider();

    // QQuickImageProvider 必须重写的核心取图接口
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

    // 供 C++ 后端算子存入最新算好的图像
    void setImage(const QString &nodeId, const QImage &image);

private:
    QHash<QString, QImage> m_images;
    QMutex m_mutex; // 保证多线程读写安全
};

#endif // PREVIEWIMAGEPROVIDER_H
