#ifndef RUNTIMEVALUE_H
#define RUNTIMEVALUE_H

#include <QImage>
#include <QList>
#include <QString>
#include <QVariant>
#include <QVariantMap>

class RuntimeValue
{
public:
    RuntimeValue() = default;
    RuntimeValue(const QString &type, const QVariant &payload);

    static RuntimeValue image(const QImage &image, const QString &type = QStringLiteral("IMAGE"));
    static RuntimeValue token(const QString &type, const QVariantMap &payload);

    bool isValid() const;
    QString type() const;
    QVariant payload() const;
    QImage imageValue() const;
    QVariantMap mapValue() const;

private:
    QString m_type;
    QVariant m_payload;
};

using RuntimeValueList = QList<RuntimeValue>;

class RuntimeResult
{
public:
    RuntimeResult() = default;

    static RuntimeResult success(const RuntimeValueList &values = RuntimeValueList());
    static RuntimeResult failure(const QString &message);

    bool isOk() const;
    RuntimeValueList values() const;
    QString errorMessage() const;

private:
    RuntimeResult(bool ok, const RuntimeValueList &values, const QString &errorMessage);

    bool m_ok = true;
    RuntimeValueList m_values;
    QString m_errorMessage;
};

#endif // RUNTIMEVALUE_H
