#ifndef CONFIGMANAGER_H
#define CONFIGMANAGER_H

#include <QObject>
#include <QVariantList>

class ConfigManager : public QObject
{
    Q_OBJECT
public:
    explicit ConfigManager(QObject *parent = nullptr);

    // 暴露给 QML 获取所有节点定义的接口
    Q_INVOKABLE QVariantList getNodeTypes() const;

private:
    QVariantList m_nodeTypes;
    void loadConfig(); // 启动时读取 JSON
};

#endif
