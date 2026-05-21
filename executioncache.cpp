#include "executioncache.h"

#include <QMutexLocker>

bool ExecutionCache::find(const QString &cacheKey, ExecutionCacheEntry *entry) const
{
    QMutexLocker locker(&m_mutex);
    const auto it = m_entries.constFind(cacheKey);
    if (it == m_entries.constEnd()) {
        return false;
    }

    if (entry) {
        *entry = it.value();
    }
    return true;
}

void ExecutionCache::store(const QString &cacheKey, const ExecutionCacheEntry &entry)
{
    QMutexLocker locker(&m_mutex);
    m_entries.insert(cacheKey, entry);
}

void ExecutionCache::clear()
{
    QMutexLocker locker(&m_mutex);
    m_entries.clear();
}

int ExecutionCache::size() const
{
    QMutexLocker locker(&m_mutex);
    return m_entries.size();
}
