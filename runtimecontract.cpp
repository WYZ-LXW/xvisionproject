#include "runtimecontract.h"

#include "datatyperegistry.h"
#include "nodeexecutor.h"

#include <QHash>
#include <QVariantMap>

namespace {

QString nodeLabel(const NodeData &node)
{
    if (!node.title.isEmpty()) {
        return QString("%1 (%2)").arg(node.title, node.id);
    }
    return node.id;
}

QString portType(const QVariantList &ports, int index)
{
    if (index < 0 || index >= ports.size()) {
        return QString();
    }

    const QVariantMap port = ports[index].toMap();
    return port.value("type", "ANY").toString();
}

bool canConnectTypes(const QString &sourceType, const QString &targetType)
{
    return DataTypeRegistry::canConnectTypes(sourceType, targetType);
}

bool isSupportedBackend(const QString &backend)
{
    return backend == "local_cpp" || backend == "python";
}

} // namespace

QString RuntimeValidationIssue::severityName() const
{
    return severity == Warning ? QStringLiteral("warning") : QStringLiteral("error");
}

QVariantMap RuntimeValidationIssue::toVariantMap() const
{
    QVariantMap map;
    map["severity"] = severityName();
    map["code"] = code;
    map["nodeId"] = nodeId;
    map["portIndex"] = portIndex;
    map["message"] = message;
    return map;
}

QString RuntimeContract::executorId(const NodeData &node)
{
    const QString executor = node.runtime.value("executor").toString();
    return executor.isEmpty() ? node.type : executor;
}

QString RuntimeContract::backendId(const NodeData &node)
{
    const QString backend = node.runtime.value("backend").toString();
    return backend.isEmpty() ? QStringLiteral("local_cpp") : backend;
}

bool RuntimeContract::isTerminalNode(const NodeData &node)
{
    if (node.runtime.contains("terminal")) {
        return node.runtime.value("terminal").toBool();
    }

    return node.type.startsWith("Save");
}

QSet<QString> RuntimeContract::terminalNodeIds(const GraphSnapshot &snapshot)
{
    QSet<QString> terminals;

    for (const NodeData &node : snapshot.nodes) {
        if (isTerminalNode(node)) {
            terminals.insert(node.id);
        }
    }

    return terminals;
}

QList<RuntimeValidationIssue> RuntimeContract::validate(const GraphSnapshot &snapshot)
{
    QList<RuntimeValidationIssue> issues;
    QHash<QString, NodeData> nodesById;
    QSet<QString> claimedInputs;

    for (const NodeData &node : snapshot.nodes) {
        if (node.id.isEmpty()) {
            issues.append({RuntimeValidationIssue::Error, "empty_node_id", {}, -1, "Workflow contains a node with an empty id."});
            continue;
        }

        if (nodesById.contains(node.id)) {
            issues.append({RuntimeValidationIssue::Error, "duplicate_node_id", node.id, -1,
                           QString("Duplicate node id: %1").arg(node.id)});
            continue;
        }

        const QString backend = backendId(node);
        if (!isSupportedBackend(backend)) {
            issues.append({RuntimeValidationIssue::Error, "unsupported_backend", node.id, -1,
                           QString("Unsupported runtime backend for %1: %2").arg(nodeLabel(node), backend)});
        }

        const QString executor = executorId(node);
        if (executor.isEmpty()) {
            issues.append({RuntimeValidationIssue::Error, "missing_executor", node.id, -1,
                           QString("Node has no runtime executor: %1").arg(nodeLabel(node))});
        } else if (backend == "local_cpp" && !NodeFactory::hasExecutor(executor)) {
            issues.append({RuntimeValidationIssue::Error, "unimplemented_executor", node.id, -1,
                           QString("local_cpp executor is not implemented for %1: %2").arg(nodeLabel(node), executor)});
        }

        nodesById.insert(node.id, node);
    }

    if (terminalNodeIds(snapshot).isEmpty()) {
        issues.append({RuntimeValidationIssue::Error, "missing_terminal_node", {}, -1,
                       "Current workflow has no output node. Add a SaveImage node before running."});
    }

    for (const ConnectionData &conn : snapshot.connections) {
        if (!nodesById.contains(conn.fromNodeId)) {
            issues.append({RuntimeValidationIssue::Error, "missing_source_node", conn.fromNodeId, -1,
                           QString("Connection references missing source node: %1").arg(conn.fromNodeId)});
            continue;
        }
        if (!nodesById.contains(conn.toNodeId)) {
            issues.append({RuntimeValidationIssue::Error, "missing_target_node", conn.toNodeId, -1,
                           QString("Connection references missing target node: %1").arg(conn.toNodeId)});
            continue;
        }

        const NodeData sourceNode = nodesById.value(conn.fromNodeId);
        const NodeData targetNode = nodesById.value(conn.toNodeId);
        const QString sourceType = portType(sourceNode.outputs, conn.fromPortIndex);
        const QString targetType = portType(targetNode.inputs, conn.toPortIndex);

        if (sourceType.isEmpty()) {
            issues.append({RuntimeValidationIssue::Error, "missing_output_port", sourceNode.id, conn.fromPortIndex,
                           QString("Connection references missing output port: %1[%2]").arg(sourceNode.id).arg(conn.fromPortIndex)});
            continue;
        }
        if (targetType.isEmpty()) {
            issues.append({RuntimeValidationIssue::Error, "missing_input_port", targetNode.id, conn.toPortIndex,
                           QString("Connection references missing input port: %1[%2]").arg(targetNode.id).arg(conn.toPortIndex)});
            continue;
        }

        if (!DataTypeRegistry::isKnownType(sourceType)) {
            issues.append({RuntimeValidationIssue::Error, "unknown_source_port_type", sourceNode.id, conn.fromPortIndex,
                           QString("Unknown output port type: %1[%2] %3")
                              .arg(sourceNode.id)
                              .arg(conn.fromPortIndex)
                              .arg(sourceType)});
            continue;
        }
        if (!DataTypeRegistry::isKnownType(targetType)) {
            issues.append({RuntimeValidationIssue::Error, "unknown_target_port_type", targetNode.id, conn.toPortIndex,
                           QString("Unknown input port type: %1[%2] %3")
                              .arg(targetNode.id)
                              .arg(conn.toPortIndex)
                              .arg(targetType)});
            continue;
        }

        const QString inputKey = QString("%1:%2").arg(targetNode.id).arg(conn.toPortIndex);
        if (claimedInputs.contains(inputKey)) {
            issues.append({RuntimeValidationIssue::Error, "duplicate_input_connection", targetNode.id, conn.toPortIndex,
                           QString("Input port has more than one connection: %1[%2]").arg(targetNode.id).arg(conn.toPortIndex)});
        }
        claimedInputs.insert(inputKey);

        if (!canConnectTypes(sourceType, targetType)) {
            issues.append({RuntimeValidationIssue::Error, "port_type_mismatch", targetNode.id, conn.toPortIndex,
                           QString("Port type mismatch: %1[%2] %3 -> %4[%5] %6")
                              .arg(sourceNode.id)
                              .arg(conn.fromPortIndex)
                              .arg(sourceType)
                              .arg(targetNode.id)
                              .arg(conn.toPortIndex)
                              .arg(targetType)});
        }
    }

    return issues;
}

bool RuntimeContract::hasErrors(const QList<RuntimeValidationIssue> &issues)
{
    for (const RuntimeValidationIssue &issue : issues) {
        if (issue.isError()) {
            return true;
        }
    }
    return false;
}

QString RuntimeContract::formatIssues(const QList<RuntimeValidationIssue> &issues)
{
    QStringList messages;
    for (const RuntimeValidationIssue &issue : issues) {
        messages.append(issue.message);
    }
    return messages.join(QStringLiteral("\n"));
}

QVariantList RuntimeContract::issuesToVariantList(const QList<RuntimeValidationIssue> &issues)
{
    QVariantList list;
    for (const RuntimeValidationIssue &issue : issues) {
        list.append(issue.toVariantMap());
    }
    return list;
}
