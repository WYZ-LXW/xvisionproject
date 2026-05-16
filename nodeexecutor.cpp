#include "nodeexecutor.h"
#include "previewimageprovider.h"
#include <QImage>
#include <QDebug>

extern PreviewImageProvider *g_imageProvider;

// ================= 具体算子实现 =================

// 1. 加载图像算子：增加路径清洗逻辑
class LoadImageExecutor : public AbstractNodeExecutor {
public:
    QVariantList compute(const NodeData &node, const QVariantList &inData) override {
        Q_UNUSED(inData);
        QString filename = "";
        for (const QVariant &p : node.params) {
            QVariantMap pMap = p.toMap();
            if (pMap["name"].toString() == "IMAGE") filename = pMap["value"].toString();
        }

        // 【核心修复】：彻底清洗 Windows 复制粘贴带来的隐形控制字符和首尾空格
        filename = filename.remove(QChar(0x202A)) // 移除 LRE (从左到右嵌入标记)
                       .remove(QChar(0x202B)) // 移除 RLE
                       .remove(QChar(0x202C)) // 移除 PDF
                       .trimmed();            // 移除首尾空白字符

        QImage img;
        if (!img.load(filename)) {
            qDebug() << "    ❌ [LoadImage] 读图失败，已清理路径:" << filename;
            img = QImage(100, 100, QImage::Format_RGB32); img.fill(Qt::red);
        } else {
            qDebug() << "    💻 [LoadImage] 加载原图成功:" << img.size();
        }

        if (g_imageProvider) g_imageProvider->setImage(node.id, img);
        return { QVariant::fromValue(img) };
    }
};

// 2. 图像缩放与反色算子：真正读取参数并执行 Resize
class PreviewImageExecutor : public AbstractNodeExecutor {
public:
    QVariantList compute(const NodeData &node, const QVariantList &inData) override {
        if (inData.isEmpty() || !inData[0].canConvert<QImage>()) return {};

        QImage inputImg = inData[0].value<QImage>();

        // 【关键修复】：从 Params 中提取 width 和 height 参数
        int targetW = 512;
        int targetH = 512;
        for (const QVariant &p : node.params) {
            QVariantMap pMap = p.toMap();
            if (pMap["name"].toString() == "width") targetW = pMap["value"].toInt();
            if (pMap["name"].toString() == "height") targetH = pMap["value"].toInt();
        }

        // 执行真正的缩放
        inputImg = inputImg.scaled(targetW, targetH, Qt::KeepAspectRatio, Qt::SmoothTransformation);

        // 保持之前的反色效果
        inputImg.invertPixels();
        qDebug() << "    ✨ [ResizeImage] 参数生效 - 缩放至:" << targetW << "x" << targetH;

        if (g_imageProvider) g_imageProvider->setImage(node.id, inputImg);

        return { QVariant::fromValue(inputImg) };
    }
};

// 3. 保存图像算子：增加路径清洗逻辑
class SaveImageExecutor : public AbstractNodeExecutor {
public:
    QVariantList compute(const NodeData &node, const QVariantList &inData) override {
        if (inData.isEmpty() || !inData[0].canConvert<QImage>()) return {};

        QImage inputImg = inData[0].value<QImage>();
        QString outFilename = "output.png";
        for (const QVariant &p : node.params) {
            QVariantMap pMap = p.toMap();
            if (pMap["name"].toString() == "filename") outFilename = pMap["value"].toString();
        }

        // 【核心修复】：彻底清洗写入路径
        outFilename = outFilename.remove(QChar(0x202A))
                          .remove(QChar(0x202B))
                          .remove(QChar(0x202C))
                          .trimmed();

        if (inputImg.save(outFilename)) {
            qDebug() << "    💾 [SaveImage] 已成功物理存至:" << outFilename;
        } else {
            qDebug() << "    ❌ [SaveImage] 物理保存失败，请检查目录权限:" << outFilename;
        }

        if (g_imageProvider) g_imageProvider->setImage(node.id, inputImg);
        return {};
    }
};

// 工厂注册保持不变...
AbstractNodeExecutor* NodeFactory::create(const QString &nodeType) {
    if (nodeType == "LoadImage") return new LoadImageExecutor();
    if (nodeType == "ResizeImage") return new PreviewImageExecutor();
    if (nodeType == "SaveImage") return new SaveImageExecutor();
    return nullptr;
}
