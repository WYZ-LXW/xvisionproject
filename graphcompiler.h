#ifndef GRAPHCOMPILER_H
#define GRAPHCOMPILER_H

#include "executionplan.h"

class GraphCompiler
{
public:
    static ExecutionPlan compile(const GraphSnapshot &snapshot);

private:
    static QSet<QString> findActiveNodes(const GraphSnapshot &snapshot, const QSet<QString> &terminalNodeIds);
    static QStringList compileExecutionOrder(const GraphSnapshot &snapshot, const QSet<QString> &activeNodeIds);
    static QList<RuntimeValidationIssue> validateActiveInputs(const GraphSnapshot &snapshot, const QSet<QString> &activeNodeIds);
};

#endif // GRAPHCOMPILER_H
