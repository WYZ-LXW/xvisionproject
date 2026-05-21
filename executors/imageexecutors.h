#ifndef IMAGEEXECUTORS_H
#define IMAGEEXECUTORS_H

#include "../nodeexecutor.h"

#include <QStringList>

QStringList imageExecutorIds();
AbstractNodeExecutor *createImageExecutor(const QString &nodeType);

#endif // IMAGEEXECUTORS_H
