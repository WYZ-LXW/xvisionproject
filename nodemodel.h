#ifndef NODEMODEL_H
#define NODEMODEL_H

#include <QAbstractListModel>
#include <QVariantMap>
#include <QVariantList>
#include <QList>
#include <QString>
#include <QJsonArray>
#include <QJsonObject>

// 存放单个节点数据的结构体
struct NodeData {
    QString id;
    QString type;
    QString title;
    qreal x;
    qreal y;
    QVariantList inputs;
    QVariantList outputs;
    QVariantList params;
};

class NodeModel : public QAbstractListModel
{
    Q_OBJECT
public:
    // 定义 QML 可以访问的属性角色 (Roles)
    enum NodeRoles {
        IdRole = Qt::UserRole + 1,
        TypeRole,
        TitleRole,
        XRole,
        YRole,
        InputsRole,
        OutputsRole,
        ParamsRole
    };

    explicit NodeModel(QObject *parent = nullptr);

    // QAbstractListModel 必须重写的三个核心函数
    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    // ----- 供 QML 调用的接口 (必须加 Q_INVOKABLE) -----

    // 添加节点 (接收从 QML 传来的 JS Object)
    Q_INVOKABLE void addNode(const QVariantMap &nodeMap);

    // 移动节点坐标
    Q_INVOKABLE void moveNode(const QString &id, qreal x, qreal y);

    // 获取指定节点的所有数据 (用于右侧属性面板)
    Q_INVOKABLE QVariantMap getNode(const QString &id) const;

    // 修改指定节点的指定参数值
    Q_INVOKABLE void updateNodeParam(const QString &nodeId, const QString &paramName, const QVariant &newValue);

    // JSON 序列化与反序列化
    QJsonArray toJson() const;
    void fromJson(const QJsonArray &jsonArray);
    void clear(); // 清空当前数据

    // 供执行引擎读取所有节点 ID
    QStringList getAllNodeIds() const;

    // 供引擎直接获取 C++ 结构体数据
    NodeData getNodeById(const QString &id) const;

    // 安全删除节点
    Q_INVOKABLE void removeNode(const QString &nodeId);

private:
    QList<NodeData> m_nodes; // 真实的底层数据池
};

#endif // NODEMODEL_H
