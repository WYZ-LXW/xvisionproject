#include "localcppbackend.h"

#include "nodeexecutor.h"
#include "runtimecontract.h"

#include <QScopedPointer>

QString LocalCppBackend::backendId() const
{
    return QStringLiteral("local_cpp");
}

bool LocalCppBackend::canExecute(const NodeData &node) const
{
    return NodeFactory::hasExecutor(RuntimeContract::executorId(node));
}

RuntimeResult LocalCppBackend::execute(const NodeData &node, const RuntimeValueList &inputs)
{
    const QString executorId = RuntimeContract::executorId(node);
    QScopedPointer<AbstractNodeExecutor> executor(NodeFactory::create(executorId));
    if (!executor) {
        return RuntimeResult::failure(QString("Node executor is not implemented: %1").arg(executorId));
    }

    return executor->compute(node, inputs);
}
