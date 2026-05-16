#include "graphexecutor.h"
#include <QQueue>
#include <QDebug>
#include <utility>

#include "nodeexecutor.h"

GraphExecutor::GraphExecutor(NodeModel *nodeModel, ConnectionModel *connModel, QObject *parent)
    : QObject(parent), m_nodeModel(nodeModel), m_connModel(connModel)
{
}

// 完整替换原来的 executeGraph 函数：
void GraphExecutor::executeGraph()
{
    emit executionStarted();
    m_dataBus.clear();

    QStringList executionOrder = compileDAG();

    if (executionOrder.isEmpty() && m_nodeModel->rowCount() > 0) {
        emit executionError("运行失败：检测到死循环 (Cycle Detected)！");
        return;
    }

    qDebug() << "========== 开始执行工作流 ==========";

    for (const QString &nodeId : executionOrder) {
        NodeData node = m_nodeModel->getNodeById(nodeId);
        qDebug() << "--> 正在执行节点：" << node.title << "(" << nodeId << ")";

        // 1. 【收集输入】：去总线寻找上游发来的数据
        QVariantList inData;
        for (int i = 0; i < node.inputs.size(); ++i) {
            ConnectionData conn = m_connModel->findInputConnection(nodeId, i);
            if (conn.id.isEmpty()) {
                inData.append(QVariant()); // 这个端口没连线，传入空值
            } else {
                // 拼接 Key，比如 "node_1_OUT_0"
                QString busKey = QString("%1_OUT_%2").arg(conn.fromNodeId).arg(conn.fromPortIndex);
                inData.append(m_dataBus.getValue(busKey));
            }
        }

        // 2. 【实例化算子】
        AbstractNodeExecutor* executor = NodeFactory::create(node.type);
        if (!executor) {
            qDebug() << "    ⚠️ 警告：暂未实现算子类型 -" << node.type;
            continue; // 跳过执行
        }

        // 3. 【执行核心算法】
        QVariantList outData = executor->compute(node, inData);

        // 4. 【广播输出】：将计算结果写入数据总线，供下游使用
        for (int i = 0; i < outData.size(); ++i) {
            QString busKey = QString("%1_OUT_%2").arg(nodeId).arg(i);
            m_dataBus.setValue(busKey, outData[i]);
        }

        // 【新增】：每次只要某个节点算完，立刻通知前端 UI 尝试加载预览图！
        emit nodePreviewUpdated(nodeId);

        // 用完销毁算子实例
        delete executor;
    }

    qDebug() << "========== 工作流执行完毕 ==========";
    emit executionFinished(executionOrder);
}

// ======================= 核心引擎算法升级 =======================

// 算法 1：终点回溯与惰性剪枝 (Lazy Evaluation Pruning)
QSet<QString> GraphExecutor::getPrunedActiveNodes()
{
    QStringList allNodes = m_nodeModel->getAllNodeIds();
    QList<ConnectionData> allConns = m_connModel->getAllConnections();

    // 1. 构建【逆向邻接表】(子节点 -> 父节点列表)，用来往回摸瓜
    QHash<QString, QStringList> reverseAdjList;
    for (const auto &conn : allConns) {
        reverseAdjList[conn.toNodeId].append(conn.fromNodeId);
    }

    // 2. 寻找所有【终点节点 (Sink Nodes)】
    // 规则：只要节点类型以 "Save" 开头（后续可加上 Preview 等），就认为是副作用终点
    QQueue<QString> bfsQueue;
    QSet<QString> activeSet;

    for (const QString &nodeId : allNodes) {
        NodeData node = m_nodeModel->getNodeById(nodeId);
        if (node.type.startsWith("Save")) {
            bfsQueue.enqueue(nodeId);
            activeSet.insert(nodeId);
        }
    }

    // 如果当前画布没有任何输出终点，直接返回空集合
    if (bfsQueue.isEmpty()) {
        qDebug() << "  [引擎提示] 当前工作流没有发现有效的输出终点(如 SaveImage)，跳过执行。";
        return QSet<QString>();
    }

    // 3. 广度优先搜索 (BFS) 逆向回溯所有祖先依赖
    while (!bfsQueue.isEmpty()) {
        QString current = bfsQueue.dequeue();

        // 查找是谁连向了 current
        for (const QString &parent : reverseAdjList[current]) {
            // 如果这个父节点还没被加入集合，加进去并继续往回找
            if (!activeSet.contains(parent)) {
                activeSet.insert(parent);
                bfsQueue.enqueue(parent);
            }
        }
    }

    return activeSet;
}


// 算法 2：仅针对保留节点的 Kahn 拓扑排序与死循环检测
QStringList GraphExecutor::compileDAG()
{
    // 1. 【核心质变】：先拿到修剪后的有效节点集合
    QSet<QString> activeNodes = getPrunedActiveNodes();
    if (activeNodes.isEmpty()) {
        return QStringList(); // 没有需要执行的节点
    }

    QList<ConnectionData> allConns = m_connModel->getAllConnections();

    QHash<QString, QStringList> adjList;
    QHash<QString, int> inDegree;

    // 初始化有效节点的入度为 0
    for (const QString &id : activeNodes) {
        inDegree[id] = 0;
    }

    // 2. 仅针对有效节点构建正向图
    for (const auto &conn : allConns) {
        // 只有连线的两端都在有效集合内，这条线才算数！
        if (activeNodes.contains(conn.fromNodeId) && activeNodes.contains(conn.toNodeId)) {
            adjList[conn.fromNodeId].append(conn.toNodeId);
            inDegree[conn.toNodeId]++;
        }
    }

    // 3. 找出入度为 0 的起始节点
    QQueue<QString> zeroInDegreeQueue;
    for (auto it = inDegree.begin(); it != inDegree.end(); ++it) {
        if (it.value() == 0) {
            zeroInDegreeQueue.enqueue(it.key());
        }
    }

    QStringList executionOrder;

    // 4. 抽丝剥茧排序
    while (!zeroInDegreeQueue.isEmpty()) {
        QString current = zeroInDegreeQueue.dequeue();
        executionOrder.append(current);

        for (const QString &neighbor : adjList[current]) {
            inDegree[neighbor]--;
            if (inDegree[neighbor] == 0) {
                zeroInDegreeQueue.enqueue(neighbor);
            }
        }
    }

    // 5. 【严格死循环检测】
    // 如果排好序的节点数不等于参与计算的有效节点数，说明有效图里存在死循环
    if (executionOrder.size() != activeNodes.size()) {
        return QStringList();
    }

    // 打印剪枝成果供开发者观赏
    QStringList prunedNodes;
    for (const QString &id : m_nodeModel->getAllNodeIds()) {
        if (!activeNodes.contains(id)) prunedNodes.append(id);
    }
    if (!prunedNodes.isEmpty()) {
        qDebug() << "  ✂️ [惰性剪枝成功] 丢弃了无依赖贡献的节点:" << prunedNodes;
    }

    return executionOrder;
}
