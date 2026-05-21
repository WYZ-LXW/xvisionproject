#ifndef DATATYPEREGISTRY_H
#define DATATYPEREGISTRY_H

#include <QHash>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

struct DataTypeDefinition {
    QString id;
    QString title;
    QString color;
    QStringList compatibleTypes;

    QVariantMap toVariantMap() const;
};

class DataTypeRegistry : public QObject
{
    Q_OBJECT
public:
    explicit DataTypeRegistry(QObject *parent = nullptr);

    Q_INVOKABLE QVariantList getDataTypes() const;
    Q_INVOKABLE QVariantMap getDataType(const QString &typeId) const;
    Q_INVOKABLE bool hasDataType(const QString &typeId) const;
    Q_INVOKABLE bool canConnect(const QString &sourceType, const QString &targetType) const;
    Q_INVOKABLE QString colorForType(const QString &typeId) const;

    static QString anyTypeId();
    static QString defaultColor();
    static bool isKnownType(const QString &typeId);
    static bool canConnectTypes(const QString &sourceType, const QString &targetType);
    static QString typeColor(const QString &typeId);
    static QStringList typeIds();

private:
    static const QHash<QString, DataTypeDefinition> &definitions();
    static QString normalizeTypeId(const QString &typeId);
};

#endif // DATATYPEREGISTRY_H
