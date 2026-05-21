#ifndef NODEEXECUTIONBACKEND_H
#define NODEEXECUTIONBACKEND_H

#include "nodemodel.h"
#include "runtimevalue.h"

#include <QString>

class NodeExecutionBackend
{
public:
    virtual ~NodeExecutionBackend() = default;

    virtual QString backendId() const = 0;
    virtual bool canExecute(const NodeData &node) const = 0;
    virtual RuntimeResult execute(const NodeData &node, const RuntimeValueList &inputs) = 0;
};

#endif // NODEEXECUTIONBACKEND_H
