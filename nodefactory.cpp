#include "nodeexecutor.h"

#include "executors/imageexecutors.h"

QStringList NodeFactory::executorIds()
{
    return imageExecutorIds();
}

bool NodeFactory::hasExecutor(const QString &nodeType)
{
    return imageExecutorIds().contains(nodeType);
}

AbstractNodeExecutor *NodeFactory::create(const QString &nodeType)
{
    if (AbstractNodeExecutor *executor = createImageExecutor(nodeType)) {
        return executor;
    }
    return nullptr;
}
