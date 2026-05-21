#include "workspacepaths.h"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QProcessEnvironment>
#include <QStandardPaths>

namespace {

bool looksLikeProjectRoot(const QDir &dir)
{
    return QFileInfo::exists(dir.filePath("CMakeLists.txt"))
        && QFileInfo::exists(dir.filePath("nodes_config.json"));
}

QString findProjectRootFrom(const QString &startPath)
{
    if (startPath.isEmpty()) {
        return QString();
    }

    QFileInfo startInfo(startPath);
    QDir dir(startInfo.isDir() ? startInfo.absoluteFilePath() : startInfo.absolutePath());

    while (true) {
        if (looksLikeProjectRoot(dir)) {
            return dir.absolutePath();
        }
        if (!dir.cdUp()) {
            break;
        }
    }

    return QString();
}

} // namespace

QString WorkspacePaths::cleanPath(QString path)
{
    return path.remove(QChar(0x202A))
        .remove(QChar(0x202B))
        .remove(QChar(0x202C))
        .trimmed();
}

QString WorkspacePaths::workspaceRoot()
{
    const QString envRoot = QProcessEnvironment::systemEnvironment().value("SIZ_WORKSPACE_ROOT");
    if (!envRoot.isEmpty()) {
        return QDir(envRoot).absolutePath();
    }

#ifdef SIZ_PROJECT_SOURCE_DIR
    const QString compiledRoot = QString::fromUtf8(SIZ_PROJECT_SOURCE_DIR);
    if (looksLikeProjectRoot(QDir(compiledRoot))) {
        return QDir(compiledRoot).absolutePath();
    }
#endif

    const QStringList candidates = {
        QDir::currentPath(),
        QCoreApplication::applicationDirPath()
    };

    for (const QString &candidate : candidates) {
        const QString projectRoot = findProjectRootFrom(candidate);
        if (!projectRoot.isEmpty()) {
            return projectRoot;
        }
    }

    const QString appData = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    if (!appData.isEmpty()) {
        return appData;
    }

    return QDir::currentPath();
}

QString WorkspacePaths::resolvePath(const QString &path)
{
    const QString cleanedPath = cleanPath(path);
    QFileInfo info(cleanedPath);
    if (info.isRelative()) {
        info = QFileInfo(QDir(workspaceRoot()), cleanedPath);
    }
    return info.absoluteFilePath();
}

bool WorkspacePaths::ensureParentDirectory(const QString &filePath)
{
    const QFileInfo info(filePath);
    QDir dir = info.dir();
    return dir.exists() || dir.mkpath(".");
}
