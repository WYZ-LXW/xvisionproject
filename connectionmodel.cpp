#include "connectionmodel.h"

ConnectionModel::ConnectionModel(QObject *parent)
    : QAbstractListModel(parent)
{
}

int ConnectionModel::rowCount(const QModelIndex &parent) const
{
    if (parent.isValid()) return 0;
    return m_connections.size();
}

QVariant ConnectionModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_connections.size()) return QVariant();

    const ConnectionData &conn = m_connections[index.row()];

    switch (role) {
    case IdRole: return conn.id;
    case FromNodeIdRole: return conn.fromNodeId;
    case FromPortIndexRole: return conn.fromPortIndex;
    case ToNodeIdRole: return conn.toNodeId;
    case ToPortIndexRole: return conn.toPortIndex;
    default: return QVariant();
    }
}

QHash<int, QByteArray> ConnectionModel::roleNames() const
{
    QHash<int, QByteArray> roles;
    roles[IdRole] = "connectionId";
    roles[FromNodeIdRole] = "fromNodeId";
    roles[FromPortIndexRole] = "fromPortIndex";
    roles[ToNodeIdRole] = "toNodeId";
    roles[ToPortIndexRole] = "toPortIndex";
    return roles;
}

void ConnectionModel::addConnection(const QString &fromNode, int fromPort, const QString &toNode, int toPort)
{
    // // 防止重复连线（同一个输入端口只能接一根线）
    // for (const auto& conn : m_connections) {
    //     if (conn.toNodeId == toNode && conn.toPortIndex == toPort) {
    //         return; // 已经有线连到这个输入端口了，拒绝（或者可以在这里做替换逻辑）
    //     }
    // }

    // 【修改】：防止重复连线，并实现“新线替换旧线”逻辑
    for (int i = 0; i < m_connections.size(); ++i) {
        if (m_connections[i].toNodeId == toNode && m_connections[i].toPortIndex == toPort) {
            // 如果目标输入端口已经有线了，先把它删掉！
            beginRemoveRows(QModelIndex(), i, i);
            m_connections.removeAt(i);
            endRemoveRows();
            break; // 一个输入端口最多只有一根线，删完就可以 break 了
        }
    }

    beginInsertRows(QModelIndex(), m_connections.size(), m_connections.size());

    ConnectionData conn;
    conn.id = QString("conn_%1").arg(m_counter++);
    conn.fromNodeId = fromNode;
    conn.fromPortIndex = fromPort;
    conn.toNodeId = toNode;
    conn.toPortIndex = toPort;

    m_connections.append(conn);
    endInsertRows();
    emit documentChanged();
}

void ConnectionModel::removeConnection(const QString &connectionId)
{
    for (int i = 0; i < m_connections.size(); ++i) {
        if (m_connections[i].id == connectionId) {
            beginRemoveRows(QModelIndex(), i, i);
            m_connections.removeAt(i);
            endRemoveRows();
            emit documentChanged();
            break;
        }
    }
}

void ConnectionModel::removeConnectionByPort(const QString &nodeId, int portIndex, bool isInput)
{
    bool removed = false;
    // 倒序遍历，安全删除匹配的连线
    for (int i = m_connections.size() - 1; i >= 0; --i) {
        const auto& conn = m_connections[i];
        bool match = false;

        if (isInput) {
            match = (conn.toNodeId == nodeId && conn.toPortIndex == portIndex);
        } else {
            match = (conn.fromNodeId == nodeId && conn.fromPortIndex == portIndex);
        }

        if (match) {
            beginRemoveRows(QModelIndex(), i, i);
            m_connections.removeAt(i);
            endRemoveRows();
            removed = true;
        }
    }
    if (removed) {
        emit documentChanged();
    }
}


void ConnectionModel::clear()
{
    const bool hadConnections = !m_connections.isEmpty();
    beginResetModel();
    m_connections.clear();
    m_counter = 0;
    endResetModel();
    if (hadConnections) {
        emit documentChanged();
    }
}

QJsonArray ConnectionModel::toJson() const
{
    QJsonArray arr;
    for (const auto &conn : m_connections) {
        QJsonObject obj;
        obj["id"] = conn.id;
        obj["fromNodeId"] = conn.fromNodeId;
        obj["fromPortIndex"] = conn.fromPortIndex;
        obj["toNodeId"] = conn.toNodeId;
        obj["toPortIndex"] = conn.toPortIndex;
        arr.append(obj);
    }
    return arr;
}

void ConnectionModel::fromJson(const QJsonArray &jsonArray)
{
    clear();
    if (jsonArray.isEmpty()) return;

    beginInsertRows(QModelIndex(), 0, jsonArray.size() - 1);
    int maxConnId = 0;
    for (const QJsonValue &val : jsonArray) {
        QJsonObject obj = val.toObject();
        ConnectionData conn;
        conn.id = obj["id"].toString();
        conn.fromNodeId = obj["fromNodeId"].toString();
        conn.fromPortIndex = obj["fromPortIndex"].toInt();
        conn.toNodeId = obj["toNodeId"].toString();
        conn.toPortIndex = obj["toPortIndex"].toInt();
        m_connections.append(conn);

        // 维护计数器，防止继续连线时 ID 冲突
        int num = QString(conn.id).replace("conn_", "").toInt();
        if (num > maxConnId) maxConnId = num;
    }
    m_counter = maxConnId + 1;
    endInsertRows();
}

QList<ConnectionData> ConnectionModel::getAllConnections() const
{
    return m_connections;
}


ConnectionData ConnectionModel::findInputConnection(const QString &toNodeId, int toPortIndex) const
{
    for (const auto &conn : m_connections) {
        if (conn.toNodeId == toNodeId && conn.toPortIndex == toPortIndex) {
            return conn;
        }
    }
    return ConnectionData(); // 返回空id代表没连线
}

void ConnectionModel::removeConnectionsByNode(const QString &nodeId)
{
    bool removed = false;
    // 倒序安全遍历删除
    for (int i = m_connections.size() - 1; i >= 0; --i) {
        if (m_connections[i].fromNodeId == nodeId || m_connections[i].toNodeId == nodeId) {
            beginRemoveRows(QModelIndex(), i, i);
            m_connections.removeAt(i);
            endRemoveRows();
            removed = true;
        }
    }
    if (removed) {
        emit documentChanged();
    }
}
