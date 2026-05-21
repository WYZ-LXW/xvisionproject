#ifndef GRAPHSNAPSHOT_H
#define GRAPHSNAPSHOT_H

#include "connectionmodel.h"
#include "nodemodel.h"

#include <QList>

struct GraphSnapshot {
    QList<NodeData> nodes;
    QList<ConnectionData> connections;
};

#endif // GRAPHSNAPSHOT_H
