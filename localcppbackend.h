#ifndef LOCALCPPBACKEND_H
#define LOCALCPPBACKEND_H

#include "nodeexecutionbackend.h"

class LocalCppBackend : public NodeExecutionBackend
{
public:
    QString backendId() const override;
    bool canExecute(const NodeData &node) const override;
    RuntimeResult execute(const NodeData &node, const RuntimeValueList &inputs) override;
};

#endif // LOCALCPPBACKEND_H
