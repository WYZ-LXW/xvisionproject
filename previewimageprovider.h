#ifndef PREVIEWIMAGEPROVIDER_H
#define PREVIEWIMAGEPROVIDER_H

#include <QHash>
#include <QImage>
#include <QMutex>
#include <QQuickImageProvider>
#include <QString>

class PreviewImageProvider : public QQuickImageProvider
{
public:
    PreviewImageProvider();

    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

    void setImage(const QString &nodeId, const QImage &image);
    void setImage(const QString &documentId, const QString &nodeId, const QImage &image);
    bool hasImage(const QString &documentId, const QString &nodeId) const;
    void clearDocument(const QString &documentId);
    void clearAll();

private:
    static QString imageKey(const QString &documentId, const QString &nodeId);

    QHash<QString, QImage> m_images;
    mutable QMutex m_mutex;
};

#endif // PREVIEWIMAGEPROVIDER_H
