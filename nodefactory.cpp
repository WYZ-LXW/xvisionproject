#include "nodeexecutor.h"

#include "executors/aiplaceholderexecutors.h"
#include "executors/imageexecutors.h"

QStringList NodeFactory::executorIds()
{
    QStringList ids = imageExecutorIds();
    ids.append(aiPlaceholderExecutorIds());
    return ids;
}

bool NodeFactory::hasExecutor(const QString &nodeType)
{
    return imageExecutorIds().contains(nodeType) || aiPlaceholderExecutorIds().contains(nodeType);
}

AbstractNodeExecutor *NodeFactory::create(const QString &nodeType)
{
    if (AbstractNodeExecutor *executor = createImageExecutor(nodeType)) {
        return executor;
    }
    if (AbstractNodeExecutor *executor = createAiPlaceholderExecutor(nodeType)) {
        return executor;
    }
    return nullptr;
}
