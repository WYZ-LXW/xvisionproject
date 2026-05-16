#ifndef NODEEXECUTOR_H
#define NODEEXECUTOR_H

#include <QVariantList>
#include <QString>
#include "nodemodel.h"

// ── 算子基类（纯黑盒） ──
class AbstractNodeExecutor {
public:
    virtual ~AbstractNodeExecutor() = default;

    // 核心计算函数
    // node: 节点自身数据（用来获取 params 里的用户配置）
    // inData: 引擎已经准备好的输入数据列表
    // 返回值: 计算结果列表（按输出端口顺序）
    virtual QVariantList compute(const NodeData &node, const QVariantList &inData) = 0;
};

// ── 算子工厂 ──
class NodeFactory {
public:
    // 根据字符串类型，动态生成对应的 C++ 实例
    static AbstractNodeExecutor* create(const QString &nodeType);
};

#endif // NODEEXECUTOR_H
