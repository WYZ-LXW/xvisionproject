#include "graphcompiler.h"

#include "runtimecontract.h"

#include <QHash>
#include <QQueue>
#include <QVariantMap>

namespace {

bool hasInputConnection(const GraphSnapshot &snapshot, const QString &nodeId, int portIndex)
{
    for (const ConnectionData &connection : snapshot.connections) {
        if (connection.toNodeId == nodeId && connection.toPortIndex == portIndex) {
            return true;
        }
    }
    return false;
}

QString portName(const QVariantList &ports, int index)
{
    if (index < 0 || index >= ports.size()) {
        return QString::number(index);
    }

    const QVariantMap port = ports[index].toMap();
    const QString name = port.value("name").toString();
    return name.isEmpty() ? QString::number(index) : name;
}

} // namespace

ExecutionPlan GraphCompiler::compile(const GraphSnapshot &snapshot)
{
    ExecutionPlan plan;
    plan.snapshot = snapshot;
    plan.issues = RuntimeContract::validate(snapshot);
    plan.terminalNodeIds = RuntimeContract::terminalNodeIds(snapshot);

    if (RuntimeContract::hasErrors(plan.issues)) {
        return plan;
    }

    plan.activeNodeIds = findActiveNodes(snapshot, plan.terminalNodeIds);
    plan.issues += validateActiveInputs(snapshot, plan.activeNodeIds);
    if (RuntimeContract::hasErrors(plan.issues)) {
        return plan;
    }

    plan.executionOrder = compileExecutionOrder(snapshot, plan.activeNodeIds);
    if (plan.executionOrder.size() != plan.activeNodeIds.size()) {
        plan.issues.append({RuntimeValidationIssue::Error, "cycle_detected", {}, -1,
                            "Execution failed: cycle detected."});
        return plan;
    }

    for (const NodeData &node : snapshot.nodes) {
        if (!plan.activeNodeIds.contains(node.id)) {
            plan.skippedNodeIds.append(node.id);
        }
    }

    return plan;
}

QSet<QString> GraphCompiler::findActiveNodes(const GraphSnapshot &snapshot, const QSet<QString> &terminalNodeIds)
{
    QHash<QString, QStringList> reverseAdjList;
    for (const ConnectionData &connection : snapshot.connections) {
        reverseAdjList[connection.toNodeId].append(connection.fromNodeId);
    }

    QQueue<QString> queue;
    QSet<QString> activeNodes;
    for (const QString &terminalNodeId : terminalNodeIds) {
        queue.enqueue(terminalNodeId);
        activeNodes.insert(terminalNodeId);
    }

    while (!queue.isEmpty()) {
        const QString current = queue.dequeue();
        for (const QString &parent : reverseAdjList.value(current)) {
            if (!activeNodes.contains(parent)) {
                activeNodes.insert(parent);
                queue.enqueue(parent);
            }
        }
    }

    return activeNodes;
}

QStringList GraphCompiler::compileExecutionOrder(const GraphSnapshot &snapshot, const QSet<QString> &activeNodeIds)
{
    QHash<QString, QStringList> adjList;
    QHash<QString, int> inDegree;

    for (const QString &nodeId : activeNodeIds) {
        inDegree.insert(nodeId, 0);
    }

    for (const ConnectionData &connection : snapshot.connections) {
        if (activeNodeIds.contains(connection.fromNodeId) && activeNodeIds.contains(connection.toNodeId)) {
            adjList[connection.fromNodeId].append(connection.toNodeId);
            inDegree[connection.toNodeId]++;
        }
    }

    QQueue<QString> queue;
    for (const NodeData &node : snapshot.nodes) {
        if (activeNodeIds.contains(node.id) && inDegree.value(node.id) == 0) {
            queue.enqueue(node.id);
        }
    }

    QStringList order;
    while (!queue.isEmpty()) {
        const QString current = queue.dequeue();
        order.append(current);

        for (const QString &neighbor : adjList.value(current)) {
            inDegree[neighbor]--;
            if (inDegree.value(neighbor) == 0) {
                queue.enqueue(neighbor);
            }
        }
    }

    return order;
}

QList<RuntimeValidationIssue> GraphCompiler::validateActiveInputs(const GraphSnapshot &snapshot, const QSet<QString> &activeNodeIds)
{
    QList<RuntimeValidationIssue> issues;

    for (const NodeData &node : snapshot.nodes) {
        if (!activeNodeIds.contains(node.id)) {
            continue;
        }

        for (int portIndex = 0; portIndex < node.inputs.size(); ++portIndex) {
            if (!hasInputConnection(snapshot, node.id, portIndex)) {
                issues.append({RuntimeValidationIssue::Error, "missing_required_input", node.id, portIndex,
                               QString("Input not connected: %1.%2").arg(node.title, portName(node.inputs, portIndex))});
            }
        }
    }

    return issues;
}
