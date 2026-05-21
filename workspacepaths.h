#ifndef WORKSPACEPATHS_H
#define WORKSPACEPATHS_H

#include <QString>

class WorkspacePaths
{
public:
    static QString cleanPath(QString path);
    static QString workspaceRoot();
    static QString resolvePath(const QString &path);
    static bool ensureParentDirectory(const QString &filePath);
};

#endif // WORKSPACEPATHS_H
