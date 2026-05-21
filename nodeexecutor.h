#ifndef NODEEXECUTOR_H
#define NODEEXECUTOR_H

#include "nodemodel.h"
#include "runtimevalue.h"

#include <QString>
#include <QStringList>

class AbstractNodeExecutor {
public:
    virtual ~AbstractNodeExecutor() = default;

    virtual RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) = 0;
};

class NodeFactory {
public:
    static QStringList executorIds();
    static bool hasExecutor(const QString &nodeType);
    static AbstractNodeExecutor *create(const QString &nodeType);
};

#endif // NODEEXECUTOR_H
