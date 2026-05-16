#include "nodemodel.h"

NodeModel::NodeModel(QObject *parent)
    : QAbstractListModel(parent)
{
}

int NodeModel::rowCount(const QModelIndex &parent) const
{
    if (parent.isValid()) return 0;
    return m_nodes.size();
}

QVariant NodeModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_nodes.size()) return QVariant();

    const NodeData &node = m_nodes[index.row()];

    switch (role) {
    case IdRole: return node.id;
    case TypeRole: return node.type;
    case TitleRole: return node.title;
    case XRole: return node.x;
    case YRole: return node.y;
    case InputsRole: return node.inputs;
    case OutputsRole: return node.outputs;
    case ParamsRole: return node.params;
    default: return QVariant();
    }
}

QHash<int, QByteArray> NodeModel::roleNames() const
{
    // 将 C++ 的 Role 映射为 QML 中可以直接使用的变量名
    QHash<int, QByteArray> roles;
    roles[IdRole] = "nodeId";
    roles[TypeRole] = "nodeType";
    roles[TitleRole] = "title";
    roles[XRole] = "x";
    roles[YRole] = "y";
    roles[InputsRole] = "inputs";
    roles[OutputsRole] = "outputs";
    roles[ParamsRole] = "params";
    return roles;
}

void NodeModel::addNode(const QVariantMap &nodeMap)
{
    // 1. 通知 UI 准备插入新行
    beginInsertRows(QModelIndex(), m_nodes.size(), m_nodes.size());

    // 2. 解析 QML 传来的数据
    NodeData node;
    node.id = nodeMap.value("nodeId").toString();
    node.type = nodeMap.value("nodeType").toString();
    node.title = nodeMap.value("title").toString();
    node.x = nodeMap.value("x").toReal();
    node.y = nodeMap.value("y").toReal();
    node.inputs = nodeMap.value("inputs").toList();
    node.outputs = nodeMap.value("outputs").toList();
    node.params = nodeMap.value("params").toList();

    // 3. 写入底层数组
    m_nodes.append(node);

    // 4. 通知 UI 插入完成，UI 会自动孵化出一个新的 Node.qml
    endInsertRows();
}

void NodeModel::moveNode(const QString &id, qreal x, qreal y)
{
    for (int i = 0; i < m_nodes.size(); ++i) {
        if (m_nodes[i].id == id) {
            m_nodes[i].x = x;
            m_nodes[i].y = y;

            // 通知 UI 这个节点的 X 和 Y 角色发生了变化
            QModelIndex index = createIndex(i, 0);
            emit dataChanged(index, index, {XRole, YRole});
            break;
        }
    }
}

QVariantMap NodeModel::getNode(const QString &id) const
{
    QVariantMap map;
    for (const auto &node : m_nodes) {
        if (node.id == id) {
            map["nodeId"] = node.id;
            map["nodeType"] = node.type;
            map["title"] = node.title;
            map["x"] = node.x;
            map["y"] = node.y;
            map["inputs"] = node.inputs;
            map["outputs"] = node.outputs;
            map["params"] = node.params;
            break;
        }
    }
    return map;
}

void NodeModel::updateNodeParam(const QString &nodeId, const QString &paramName, const QVariant &newValue)
{
    for (int i = 0; i < m_nodes.size(); ++i) {
        if (m_nodes[i].id == nodeId) {
            // 获取并修改参数列表
            QVariantList params = m_nodes[i].params;
            bool found = false;

            for (int j = 0; j < params.size(); ++j) {
                QVariantMap paramMap = params[j].toMap();
                if (paramMap.value("name").toString() == paramName) {
                    paramMap["value"] = newValue;
                    params[j] = paramMap;
                    found = true;
                    break;
                }
            }

            if (found) {
                m_nodes[i].params = params;
                // 发射信号通知 QML 刷新 ParamsRole
                QModelIndex index = createIndex(i, 0);
                emit dataChanged(index, index, {ParamsRole});
            }
            break;
        }
    }
}

QStringList NodeModel::getAllNodeIds() const
{
    QStringList ids;
    for (const auto &node : m_nodes) {
        ids.append(node.id);
    }
    return ids;
}


#include <QJsonDocument>

void NodeModel::clear()
{
    beginResetModel();
    m_nodes.clear();
    endResetModel();
}

QJsonArray NodeModel::toJson() const
{
    QJsonArray arr;
    for (const auto &node : m_nodes) {
        QJsonObject obj;
        obj["id"] = node.id;
        obj["type"] = node.type;
        obj["title"] = node.title;
        obj["x"] = node.x;
        obj["y"] = node.y;
        obj["inputs"] = QJsonArray::fromVariantList(node.inputs);
        obj["outputs"] = QJsonArray::fromVariantList(node.outputs);
        obj["params"] = QJsonArray::fromVariantList(node.params);
        arr.append(obj);
    }
    return arr;
}

void NodeModel::fromJson(const QJsonArray &jsonArray)
{
    clear();
    if (jsonArray.isEmpty()) return;

    beginInsertRows(QModelIndex(), 0, jsonArray.size() - 1);
    for (const QJsonValue &val : jsonArray) {
        QJsonObject obj = val.toObject();
        NodeData node;
        node.id = obj["id"].toString();
        node.type = obj["type"].toString();
        node.title = obj["title"].toString();
        node.x = obj["x"].toDouble();
        node.y = obj["y"].toDouble();
        node.inputs = obj["inputs"].toArray().toVariantList();
        node.outputs = obj["outputs"].toArray().toVariantList();
        node.params = obj["params"].toArray().toVariantList();
        m_nodes.append(node);
    }
    endInsertRows();
}


NodeData NodeModel::getNodeById(const QString &id) const
{
    for (const auto &node : m_nodes) {
        if (node.id == id) return node;
    }
    return NodeData(); // 返回空
}

void NodeModel::removeNode(const QString &nodeId)
{
    for (int i = 0; i < m_nodes.size(); ++i) {
        if (m_nodes[i].id == nodeId) {
            beginRemoveRows(QModelIndex(), i, i);
            m_nodes.removeAt(i);
            endRemoveRows();
            break;
        }
    }
}
