#ifndef RUNTIMECONTRACT_H
#define RUNTIMECONTRACT_H

#include "graphsnapshot.h"

#include <QList>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

struct RuntimeValidationIssue {
    enum Severity {
        Warning,
        Error
    };

    Severity severity = Error;
    QString code;
    QString nodeId;
    int portIndex = -1;
    QString message;

    bool isError() const { return severity == Error; }
    QString severityName() const;
    QVariantMap toVariantMap() const;
};

class RuntimeContract
{
public:
    static QString executorId(const NodeData &node);
    static QString backendId(const NodeData &node);
    static bool isTerminalNode(const NodeData &node);
    static QSet<QString> terminalNodeIds(const GraphSnapshot &snapshot);
    static QList<RuntimeValidationIssue> validate(const GraphSnapshot &snapshot);
    static bool hasErrors(const QList<RuntimeValidationIssue> &issues);
    static QString formatIssues(const QList<RuntimeValidationIssue> &issues);
    static QVariantList issuesToVariantList(const QList<RuntimeValidationIssue> &issues);
};

#endif // RUNTIMECONTRACT_H
