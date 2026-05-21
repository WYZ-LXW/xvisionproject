#ifndef AIPLACEHOLDEREXECUTORS_H
#define AIPLACEHOLDEREXECUTORS_H

#include "../nodeexecutor.h"

#include <QStringList>

QStringList aiPlaceholderExecutorIds();
AbstractNodeExecutor *createAiPlaceholderExecutor(const QString &nodeType);

#endif // AIPLACEHOLDEREXECUTORS_H
