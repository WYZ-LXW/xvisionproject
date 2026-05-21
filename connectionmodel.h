#ifndef CONNECTIONMODEL_H
#define CONNECTIONMODEL_H

#include <QAbstractListModel>
#include <QString>
#include <QList>
#include <QJsonArray>
#include <QJsonObject>

struct ConnectionData {
    QString id;           // 连线唯一ID (例如 "conn_1")
    QString fromNodeId;   // 源节点 ID
    int fromPortIndex;    // 源节点的输出端口索引
    QString toNodeId;     // 目标节点 ID
    int toPortIndex;      // 目标节点的输入端口索引
};

class ConnectionModel : public QAbstractListModel
{
    Q_OBJECT
public:
    enum ConnectionRoles {
        IdRole = Qt::UserRole + 1,
        FromNodeIdRole,
        FromPortIndexRole,
        ToNodeIdRole,
        ToPortIndexRole
    };

    explicit ConnectionModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    // 添加连线
    Q_INVOKABLE void addConnection(const QString &fromNode, int fromPort, const QString &toNode, int toPort);

    // 删除连线
    Q_INVOKABLE void removeConnection(const QString &connectionId);

    // 根据端口删除相关的连线
    Q_INVOKABLE void removeConnectionByPort(const QString &nodeId, int portIndex, bool isInput);

    // 供执行引擎读取所有连线
    QList<ConnectionData> getAllConnections() const;

    // 查找某个节点的特定输入端口，连着哪根线
    ConnectionData findInputConnection(const QString &toNodeId, int toPortIndex) const;

    QJsonArray toJson() const;
    void fromJson(const QJsonArray &jsonArray);
    void clear();

    // 一键删除与指定节点相关的所有进出连线
    Q_INVOKABLE void removeConnectionsByNode(const QString &nodeId);

signals:
    void documentChanged();

private:
    QList<ConnectionData> m_connections;
    int m_counter = 0; // 用于生成唯一ID
};

#endif // CONNECTIONMODEL_H
