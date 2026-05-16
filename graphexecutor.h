#ifndef GRAPHEXECUTOR_H
#define GRAPHEXECUTOR_H

#include <QObject>
#include <QHash>
#include <QVariant>
#include <QStringList>
#include "nodemodel.h"
#include "connectionmodel.h"

// ── 数据总线：用于在节点之间传递内存数据 ──
class DataBus {
public:
    void setValue(const QString &key, const QVariant &value) { m_data[key] = value; }
    QVariant getValue(const QString &key) const { return m_data.value(key); }
    void clear() { m_data.clear(); }
private:
    QHash<QString, QVariant> m_data;
};

// ── 核心调度器 ──
class GraphExecutor : public QObject
{
    Q_OBJECT
public:
    explicit GraphExecutor(NodeModel *nodeModel, ConnectionModel *connModel, QObject *parent = nullptr);

    // 暴露给 QML 点击 "Run" 时调用
    Q_INVOKABLE void executeGraph();

signals:
    // 引擎向 UI 发送信号：执行成功或报错
    void executionStarted();
    void executionFinished(const QStringList &executionOrder);
    void executionError(const QString &errorMessage);

    // 【新增】：通知 UI 特定的节点有了新画面，要求重新加载
    void nodePreviewUpdated(const QString &nodeId);

private:
    // 核心算法 1：逆向回溯，找出所有真正对输出有贡献的“有效节点集合”
    QSet<QString> getPrunedActiveNodes();

    // 核心算法 2：只针对有效节点进行拓扑排序与死循环检测
    QStringList compileDAG();

    NodeModel *m_nodeModel;
    ConnectionModel *m_connModel;
    DataBus m_dataBus;
};

#endif // GRAPHEXECUTOR_H
