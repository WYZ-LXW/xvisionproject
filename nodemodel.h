#ifndef NODEMODEL_H
#define NODEMODEL_H

#include <QAbstractListModel>
#include <QVariantMap>
#include <QVariantList>
#include <QList>
#include <QString>
#include <QJsonArray>
#include <QJsonObject>

class NodeSchemaRegistry;

// 存放单个节点数据的结构体
struct NodeData {
    QString id;
    QString type;
    QString title;
    qreal x = 0.0;
    qreal y = 0.0;
    QVariantList inputs;
    QVariantList outputs;
    QVariantList params;
    QVariantMap runtime;
    QString executionState = "idle";
    QString executionMessage;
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
        ParamsRole,
        RuntimeRole,
        ExecutionStateRole,
        ExecutionMessageRole
    };

    explicit NodeModel(QObject *parent = nullptr);
    explicit NodeModel(NodeSchemaRegistry *registry, QObject *parent = nullptr);

    // QAbstractListModel 必须重写的三个核心函数
    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    // ----- 供 QML 调用的接口 (必须加 Q_INVOKABLE) -----

    // 添加节点 (接收从 QML 传来的 JS Object)
    Q_INVOKABLE void addNode(const QVariantMap &nodeMap);

    // 根据节点定义创建节点实例，避免 QML 把完整定义复制进工作流
    Q_INVOKABLE void addNodeFromDefinition(const QString &nodeId, const QString &typeId, qreal x, qreal y);

    // 移动节点坐标
    Q_INVOKABLE void moveNode(const QString &id, qreal x, qreal y);

    // 获取指定节点的所有数据 (用于右侧属性面板)
    Q_INVOKABLE QVariantMap getNode(const QString &id) const;

    // 修改指定节点的指定参数值
    Q_INVOKABLE void updateNodeParam(const QString &nodeId, const QString &paramName, const QVariant &newValue);

    // 修改节点执行状态，供 Runtime 和 QML 展示执行反馈
    Q_INVOKABLE void setNodeState(const QString &nodeId, const QString &state, const QString &message = QString());
    Q_INVOKABLE void resetExecutionStates();

    // JSON 序列化与反序列化
    QJsonArray toJson() const;
    void fromJson(const QJsonArray &jsonArray);
    void clear(); // 清空当前数据

    // 供执行引擎读取所有节点 ID
    QStringList getAllNodeIds() const;

    // 供引擎直接获取 C++ 结构体数据
    NodeData getNodeById(const QString &id) const;
    QList<NodeData> getAllNodes() const;

    // 安全删除节点
    Q_INVOKABLE void removeNode(const QString &nodeId);

signals:
    void documentChanged();
    void nodeContentChanged(const QString &nodeId);

private:
    NodeData createNodeFromDefinition(const QString &nodeId, const QString &typeId, qreal x, qreal y) const;

    QList<NodeData> m_nodes; // 真实的底层数据池
    NodeSchemaRegistry *m_registry = nullptr;
};

#endif // NODEMODEL_H
