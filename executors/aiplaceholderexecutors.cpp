#include "aiplaceholderexecutors.h"

#include "executorhelpers.h"

#include <QColor>
#include <QDebug>
#include <QImage>
#include <QPainter>

namespace {

const QStringList kAiPlaceholderExecutorIds = {
    "LoadCheckpoint",
    "CLIPTextEncode",
    "EmptyLatentImage",
    "KSampler",
    "VAEDecode",
    "VAEEncode"
};

class LoadCheckpointExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        Q_UNUSED(inData);

        const QString checkpointName = findParam(node, "ckpt_name").value("value", "model.safetensors").toString();

        QVariantMap model = runtimeToken("MODEL", node).mapValue();
        QVariantMap clip = runtimeToken("CLIP", node).mapValue();
        QVariantMap vae = runtimeToken("VAE", node).mapValue();
        model["checkpoint"] = checkpointName;
        clip["checkpoint"] = checkpointName;
        vae["checkpoint"] = checkpointName;

        qDebug() << "[LoadCheckpoint] Placeholder checkpoint:" << checkpointName;
        return runtimeOk({
            RuntimeValue::token("MODEL", model),
            RuntimeValue::token("CLIP", clip),
            RuntimeValue::token("VAE", vae)
        });
    }
};

class CLIPTextEncodeExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        if (inData.isEmpty() || !inData[0].isValid()) {
            return runtimeError("CLIP Text Encode requires a valid CLIP input.");
        }

        QVariantMap conditioning = runtimeToken("CONDITIONING", node).mapValue();
        conditioning["text"] = findParam(node, "text").value("value").toString();
        conditioning["clip"] = inData[0].payload();

        qDebug() << "[CLIPTextEncode] Placeholder conditioning.";
        return runtimeOk({RuntimeValue::token("CONDITIONING", conditioning)});
    }
};

class EmptyLatentImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        Q_UNUSED(inData);

        QVariantMap latent = runtimeToken("LATENT", node).mapValue();
        latent["width"] = intParam(node, "width", 512, 64, 16384);
        latent["height"] = intParam(node, "height", 512, 64, 16384);
        latent["batch_size"] = intParam(node, "batch_size", 1, 1, 1024);

        qDebug() << "[EmptyLatentImage] Placeholder latent:" << latent["width"] << latent["height"];
        return runtimeOk({RuntimeValue::token("LATENT", latent)});
    }
};

class KSamplerExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        if (inData.size() < 4) {
            return runtimeError("KSampler requires model, positive, negative, and latent inputs.");
        }

        QVariantMap latent = runtimeToken("LATENT", node).mapValue();
        const QVariantMap inputLatent = inData[3].mapValue();
        latent["width"] = inputLatent.value("width", 512);
        latent["height"] = inputLatent.value("height", 512);
        latent["batch_size"] = inputLatent.value("batch_size", 1);
        latent["seed"] = intParam(node, "seed", 123456, 0, 2147483647);
        latent["steps"] = intParam(node, "steps", 20, 1, 1000);
        latent["cfg"] = doubleParam(node, "cfg", 7.5, 0.0, 100.0);
        latent["sampler"] = enumParam(node, "sampler", 0);
        latent["scheduler"] = enumParam(node, "scheduler", 0);
        latent["denoise"] = doubleParam(node, "denoise", 1.0, 0.0, 1.0);

        qDebug() << "[KSampler] Placeholder latent sample.";
        return runtimeOk({RuntimeValue::token("LATENT", latent)});
    }
};

class VAEDecodeExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        if (inData.size() < 2) {
            return runtimeError("VAE Decode requires LATENT and VAE inputs.");
        }

        const QVariantMap latent = inData[0].mapValue();
        const int width = qBound(64, latent.value("width", 512).toInt(), 4096);
        const int height = qBound(64, latent.value("height", 512).toInt(), 4096);

        QImage image(width, height, QImage::Format_RGB32);
        image.fill(QColor(54, 58, 70));

        QPainter painter(&image);
        painter.setPen(QColor(180, 190, 210));
        painter.drawText(image.rect(), Qt::AlignCenter, "VAE Decode\nplaceholder image");
        painter.end();

        qDebug() << "[VAEDecode] Placeholder image:" << image.size();
        return imageOutput(node, image);
    }
};

class VAEEncodeExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage image = imageInput(inData, 0);
        if (image.isNull() || inData.size() < 2) {
            return runtimeError("VAE Encode requires IMAGE and VAE inputs.");
        }

        QVariantMap latent = runtimeToken("LATENT", node).mapValue();
        latent["width"] = image.width();
        latent["height"] = image.height();
        latent["batch_size"] = 1;

        qDebug() << "[VAEEncode] Placeholder latent:" << image.size();
        return runtimeOk({RuntimeValue::token("LATENT", latent)});
    }
};

} // namespace

QStringList aiPlaceholderExecutorIds()
{
    return kAiPlaceholderExecutorIds;
}

AbstractNodeExecutor *createAiPlaceholderExecutor(const QString &nodeType)
{
    if (nodeType == "LoadCheckpoint") {
        return new LoadCheckpointExecutor();
    }
    if (nodeType == "CLIPTextEncode") {
        return new CLIPTextEncodeExecutor();
    }
    if (nodeType == "EmptyLatentImage") {
        return new EmptyLatentImageExecutor();
    }
    if (nodeType == "KSampler") {
        return new KSamplerExecutor();
    }
    if (nodeType == "VAEDecode") {
        return new VAEDecodeExecutor();
    }
    if (nodeType == "VAEEncode") {
        return new VAEEncodeExecutor();
    }
    return nullptr;
}
