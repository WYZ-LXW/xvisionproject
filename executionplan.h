#ifndef EXECUTIONPLAN_H
#define EXECUTIONPLAN_H

#include "graphsnapshot.h"
#include "runtimecontract.h"

#include <QList>
#include <QSet>
#include <QString>
#include <QStringList>

struct ExecutionPlan {
    GraphSnapshot snapshot;
    QSet<QString> activeNodeIds;
    QSet<QString> terminalNodeIds;
    QStringList executionOrder;
    QStringList skippedNodeIds;
    QList<RuntimeValidationIssue> issues;

    bool isValid() const { return !RuntimeContract::hasErrors(issues); }
    QString errorMessage() const { return RuntimeContract::formatIssues(issues); }
};

#endif // EXECUTIONPLAN_H
