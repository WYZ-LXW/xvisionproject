#ifndef EXECUTIONCACHE_H
#define EXECUTIONCACHE_H

#include "runtimevalue.h"

#include <QHash>
#include <QMutex>
#include <QString>
#include <QStringList>

struct ExecutionCacheEntry {
    RuntimeValueList values;
    QStringList outputSignatures;
};

class ExecutionCache
{
public:
    bool find(const QString &cacheKey, ExecutionCacheEntry *entry) const;
    void store(const QString &cacheKey, const ExecutionCacheEntry &entry);
    void clear();
    int size() const;

private:
    mutable QMutex m_mutex;
    QHash<QString, ExecutionCacheEntry> m_entries;
};

#endif // EXECUTIONCACHE_H
