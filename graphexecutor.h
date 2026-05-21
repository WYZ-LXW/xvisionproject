#ifndef GRAPHEXECUTOR_H
#define GRAPHEXECUTOR_H

#include "localcppruntime.h"

class GraphExecutor : public LocalCppRuntime
{
    Q_OBJECT
public:
    explicit GraphExecutor(NodeModel *nodeModel, ConnectionModel *connModel, QObject *parent = nullptr)
        : LocalCppRuntime(nodeModel, connModel, parent)
    {
    }
};

#endif // GRAPHEXECUTOR_H
