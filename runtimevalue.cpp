#include "runtimevalue.h"

RuntimeValue::RuntimeValue(const QString &type, const QVariant &payload)
    : m_type(type), m_payload(payload)
{
}

RuntimeValue RuntimeValue::image(const QImage &image, const QString &type)
{
    return RuntimeValue(type, QVariant::fromValue(image));
}

RuntimeValue RuntimeValue::token(const QString &type, const QVariantMap &payload)
{
    QVariantMap tokenPayload = payload;
    tokenPayload["type"] = type;
    return RuntimeValue(type, tokenPayload);
}

bool RuntimeValue::isValid() const
{
    return !m_type.isEmpty() && m_payload.isValid();
}

QString RuntimeValue::type() const
{
    return m_type;
}

QVariant RuntimeValue::payload() const
{
    return m_payload;
}

QImage RuntimeValue::imageValue() const
{
    return m_payload.canConvert<QImage>() ? m_payload.value<QImage>() : QImage();
}

QVariantMap RuntimeValue::mapValue() const
{
    return m_payload.toMap();
}

RuntimeResult::RuntimeResult(bool ok, const RuntimeValueList &values, const QString &errorMessage)
    : m_ok(ok), m_values(values), m_errorMessage(errorMessage)
{
}

RuntimeResult RuntimeResult::success(const RuntimeValueList &values)
{
    return RuntimeResult(true, values, QString());
}

RuntimeResult RuntimeResult::failure(const QString &message)
{
    return RuntimeResult(false, RuntimeValueList(), message);
}

bool RuntimeResult::isOk() const
{
    return m_ok;
}

RuntimeValueList RuntimeResult::values() const
{
    return m_values;
}

QString RuntimeResult::errorMessage() const
{
    return m_errorMessage;
}
