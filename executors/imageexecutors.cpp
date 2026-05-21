#include "imageexecutors.h"

#include "executorhelpers.h"

#include <QDebug>
#include <QImage>
#include <QPainter>
#include <QRect>
#include <QTransform>

#include <cmath>

namespace {

const QStringList kImageExecutorIds = {
    "LoadImage",
    "ResizeImage",
    "PreviewImage",
    "CropImage",
    "RotateImage",
    "FlipImage",
    "ConvertColor",
    "BrightnessContrast",
    "GammaCorrection",
    "InvertImage",
    "ThresholdImage",
    "BlurImage",
    "SharpenImage",
    "BlendImage",
    "CompositeImage",
    "ImageToMask",
    "MaskToImage",
    "SaveImage"
};

QImage emptyImageLike(const QImage &source)
{
    QImage image(1, 1, source.isNull() ? QImage::Format_ARGB32 : source.format());
    image.fill(Qt::transparent);
    return image;
}

int clampColor(double value)
{
    return qBound(0, int(std::lround(value)), 255);
}

int clampIndex(int value, int size)
{
    return qBound(0, value, size - 1);
}

QRgb pixelAt(const QImage &image, int x, int y)
{
    const int safeX = clampIndex(x, image.width());
    const int safeY = clampIndex(y, image.height());
    const QRgb *line = reinterpret_cast<const QRgb *>(image.constScanLine(safeY));
    return line[safeX];
}

QImage applyBrightnessContrast(const QImage &inputImage, int brightness, double contrast)
{
    const QImage source = inputImage.convertToFormat(QImage::Format_ARGB32);
    QImage output(source.size(), QImage::Format_ARGB32);

    for (int y = 0; y < source.height(); ++y) {
        const QRgb *srcLine = reinterpret_cast<const QRgb *>(source.constScanLine(y));
        QRgb *dstLine = reinterpret_cast<QRgb *>(output.scanLine(y));
        for (int x = 0; x < source.width(); ++x) {
            const QRgb pixel = srcLine[x];
            const int r = clampColor((qRed(pixel) - 127.5) * contrast + 127.5 + brightness);
            const int g = clampColor((qGreen(pixel) - 127.5) * contrast + 127.5 + brightness);
            const int b = clampColor((qBlue(pixel) - 127.5) * contrast + 127.5 + brightness);
            dstLine[x] = qRgba(r, g, b, qAlpha(pixel));
        }
    }

    return output;
}

QImage applyGamma(const QImage &inputImage, double gamma)
{
    const QImage source = inputImage.convertToFormat(QImage::Format_ARGB32);
    QImage output(source.size(), QImage::Format_ARGB32);
    gamma = qMax(0.01, gamma);
    const double invGamma = 1.0 / gamma;

    int lut[256];
    for (int i = 0; i < 256; ++i) {
        lut[i] = clampColor(std::pow(i / 255.0, invGamma) * 255.0);
    }

    for (int y = 0; y < source.height(); ++y) {
        const QRgb *srcLine = reinterpret_cast<const QRgb *>(source.constScanLine(y));
        QRgb *dstLine = reinterpret_cast<QRgb *>(output.scanLine(y));
        for (int x = 0; x < source.width(); ++x) {
            const QRgb pixel = srcLine[x];
            dstLine[x] = qRgba(lut[qRed(pixel)], lut[qGreen(pixel)], lut[qBlue(pixel)], qAlpha(pixel));
        }
    }

    return output;
}

QImage invertImage(const QImage &inputImage)
{
    const QImage source = inputImage.convertToFormat(QImage::Format_ARGB32);
    QImage output(source.size(), QImage::Format_ARGB32);

    for (int y = 0; y < source.height(); ++y) {
        const QRgb *srcLine = reinterpret_cast<const QRgb *>(source.constScanLine(y));
        QRgb *dstLine = reinterpret_cast<QRgb *>(output.scanLine(y));
        for (int x = 0; x < source.width(); ++x) {
            const QRgb pixel = srcLine[x];
            dstLine[x] = qRgba(255 - qRed(pixel), 255 - qGreen(pixel), 255 - qBlue(pixel), qAlpha(pixel));
        }
    }

    return output;
}

QImage thresholdImage(const QImage &inputImage, int threshold, bool inverted)
{
    const QImage source = inputImage.convertToFormat(QImage::Format_ARGB32);
    QImage output(source.size(), QImage::Format_ARGB32);

    for (int y = 0; y < source.height(); ++y) {
        const QRgb *srcLine = reinterpret_cast<const QRgb *>(source.constScanLine(y));
        QRgb *dstLine = reinterpret_cast<QRgb *>(output.scanLine(y));
        for (int x = 0; x < source.width(); ++x) {
            const QRgb pixel = srcLine[x];
            const bool high = qGray(pixel) >= threshold;
            const int value = high != inverted ? 255 : 0;
            dstLine[x] = qRgba(value, value, value, qAlpha(pixel));
        }
    }

    return output;
}

QImage boxBlurImage(const QImage &inputImage, int radius)
{
    const QImage source = inputImage.convertToFormat(QImage::Format_ARGB32);
    if (radius <= 0 || source.isNull()) {
        return source;
    }

    radius = qBound(1, radius, 64);
    const int width = source.width();
    const int height = source.height();
    const int kernelSize = radius * 2 + 1;
    QImage horizontal(source.size(), QImage::Format_ARGB32);
    QImage output(source.size(), QImage::Format_ARGB32);

    for (int y = 0; y < height; ++y) {
        const QRgb *srcLine = reinterpret_cast<const QRgb *>(source.constScanLine(y));
        QRgb *dstLine = reinterpret_cast<QRgb *>(horizontal.scanLine(y));
        int a = 0;
        int r = 0;
        int g = 0;
        int b = 0;

        for (int k = -radius; k <= radius; ++k) {
            const QRgb pixel = srcLine[clampIndex(k, width)];
            a += qAlpha(pixel);
            r += qRed(pixel);
            g += qGreen(pixel);
            b += qBlue(pixel);
        }

        for (int x = 0; x < width; ++x) {
            dstLine[x] = qRgba(r / kernelSize, g / kernelSize, b / kernelSize, a / kernelSize);
            const QRgb removePixel = srcLine[clampIndex(x - radius, width)];
            const QRgb addPixel = srcLine[clampIndex(x + radius + 1, width)];
            a += qAlpha(addPixel) - qAlpha(removePixel);
            r += qRed(addPixel) - qRed(removePixel);
            g += qGreen(addPixel) - qGreen(removePixel);
            b += qBlue(addPixel) - qBlue(removePixel);
        }
    }

    for (int x = 0; x < width; ++x) {
        int a = 0;
        int r = 0;
        int g = 0;
        int b = 0;

        for (int k = -radius; k <= radius; ++k) {
            const QRgb pixel = pixelAt(horizontal, x, k);
            a += qAlpha(pixel);
            r += qRed(pixel);
            g += qGreen(pixel);
            b += qBlue(pixel);
        }

        for (int y = 0; y < height; ++y) {
            QRgb *dstLine = reinterpret_cast<QRgb *>(output.scanLine(y));
            dstLine[x] = qRgba(r / kernelSize, g / kernelSize, b / kernelSize, a / kernelSize);
            const QRgb removePixel = pixelAt(horizontal, x, y - radius);
            const QRgb addPixel = pixelAt(horizontal, x, y + radius + 1);
            a += qAlpha(addPixel) - qAlpha(removePixel);
            r += qRed(addPixel) - qRed(removePixel);
            g += qGreen(addPixel) - qGreen(removePixel);
            b += qBlue(addPixel) - qBlue(removePixel);
        }
    }

    return output;
}

QImage sharpenImage(const QImage &inputImage, double amount)
{
    const QImage source = inputImage.convertToFormat(QImage::Format_ARGB32);
    QImage output(source.size(), QImage::Format_ARGB32);
    amount = qBound(0.0, amount, 5.0);
    const double centerWeight = 1.0 + 4.0 * amount;

    for (int y = 0; y < source.height(); ++y) {
        QRgb *dstLine = reinterpret_cast<QRgb *>(output.scanLine(y));
        for (int x = 0; x < source.width(); ++x) {
            const QRgb center = pixelAt(source, x, y);
            const QRgb left = pixelAt(source, x - 1, y);
            const QRgb right = pixelAt(source, x + 1, y);
            const QRgb up = pixelAt(source, x, y - 1);
            const QRgb down = pixelAt(source, x, y + 1);

            const int r = clampColor(qRed(center) * centerWeight
                                     - amount * (qRed(left) + qRed(right) + qRed(up) + qRed(down)));
            const int g = clampColor(qGreen(center) * centerWeight
                                     - amount * (qGreen(left) + qGreen(right) + qGreen(up) + qGreen(down)));
            const int b = clampColor(qBlue(center) * centerWeight
                                     - amount * (qBlue(left) + qBlue(right) + qBlue(up) + qBlue(down)));
            dstLine[x] = qRgba(r, g, b, qAlpha(center));
        }
    }

    return output;
}

class LoadImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        Q_UNUSED(inData);

        const QString imagePath = findParam(node, "IMAGE").value("value").toString().trimmed();
        if (imagePath.isEmpty()) {
            return runtimeError("Load Image requires an input image file.");
        }

        const QString filename = WorkspacePaths::resolvePath(imagePath);
        QImage image;
        if (!image.load(filename)) {
            qWarning() << "[LoadImage] Failed to load image:" << filename;
            return runtimeError(QString("Failed to load image: %1").arg(filename));
        } else {
            qDebug() << "[LoadImage] Loaded image:" << image.size();
        }

        return imageOutput(node, image);
    }
};

class ResizeImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Resize Image received an invalid IMAGE input.");
        }

        const int targetWidth = intParam(node, "width", 512, 1, 16384);
        const int targetHeight = intParam(node, "height", 512, 1, 16384);
        const QImage outputImage = inputImage.scaled(targetWidth, targetHeight, Qt::KeepAspectRatio, Qt::SmoothTransformation);

        qDebug() << "[ResizeImage] Resized to:" << targetWidth << "x" << targetHeight;
        return imageOutput(node, outputImage);
    }
};

class PreviewImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage image = imageInput(inData, 0);
        if (image.isNull()) {
            return runtimeError("Preview Image received an invalid IMAGE input.");
        }

        setPreviewImage(node, image);
        return runtimeOk();
    }
};

class CropImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Crop Image received an invalid IMAGE input.");
        }

        const int x = intParam(node, "x", 0, 0, inputImage.width());
        const int y = intParam(node, "y", 0, 0, inputImage.height());
        const int width = intParam(node, "width", inputImage.width(), 1, inputImage.width());
        const int height = intParam(node, "height", inputImage.height(), 1, inputImage.height());
        const QRect cropRect = QRect(x, y, width, height).intersected(inputImage.rect());
        const QImage outputImage = cropRect.isEmpty() ? emptyImageLike(inputImage) : inputImage.copy(cropRect);

        qDebug() << "[CropImage] Cropped:" << cropRect;
        return imageOutput(node, outputImage);
    }
};

class RotateImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Rotate Image received an invalid IMAGE input.");
        }

        const int mode = enumParam(node, "angle", 1);
        const int degrees = mode == 0 ? 0 : (mode == 1 ? 90 : (mode == 2 ? 180 : 270));
        const QImage outputImage = degrees == 0
            ? inputImage
            : inputImage.transformed(QTransform().rotate(degrees), Qt::SmoothTransformation);

        qDebug() << "[RotateImage] Rotated:" << degrees;
        return imageOutput(node, outputImage);
    }
};

class FlipImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Flip Image received an invalid IMAGE input.");
        }

        const int mode = enumParam(node, "mode", 0);
        const bool horizontal = mode == 0 || mode == 2;
        const bool vertical = mode == 1 || mode == 2;
        const QImage outputImage = inputImage.mirrored(horizontal, vertical);

        qDebug() << "[FlipImage] Flipped mode:" << mode;
        return imageOutput(node, outputImage);
    }
};

class ConvertColorExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Convert Color received an invalid IMAGE input.");
        }

        const int mode = enumParam(node, "mode", 0);
        QImage::Format format = QImage::Format_RGB32;
        if (mode == 1) {
            format = QImage::Format_RGBA8888;
        } else if (mode == 2) {
            format = QImage::Format_Grayscale8;
        }

        const QImage outputImage = inputImage.convertToFormat(format);
        qDebug() << "[ConvertColor] Converted mode:" << mode;
        return imageOutput(node, outputImage);
    }
};

class BrightnessContrastExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Brightness/Contrast received an invalid IMAGE input.");
        }

        const int brightness = intParam(node, "brightness", 0, -255, 255);
        const double contrast = doubleParam(node, "contrast", 1.0, 0.0, 4.0);
        const QImage outputImage = applyBrightnessContrast(inputImage, brightness, contrast);

        qDebug() << "[BrightnessContrast] brightness:" << brightness << "contrast:" << contrast;
        return imageOutput(node, outputImage);
    }
};

class GammaCorrectionExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Gamma Correction received an invalid IMAGE input.");
        }

        const double gamma = doubleParam(node, "gamma", 1.0, 0.01, 10.0);
        const QImage outputImage = applyGamma(inputImage, gamma);

        qDebug() << "[GammaCorrection] gamma:" << gamma;
        return imageOutput(node, outputImage);
    }
};

class InvertImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Invert Image received an invalid IMAGE input.");
        }

        const QImage outputImage = invertImage(inputImage);
        qDebug() << "[InvertImage] Inverted image.";
        return imageOutput(node, outputImage);
    }
};

class ThresholdImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Threshold Image received an invalid IMAGE input.");
        }

        const int threshold = intParam(node, "threshold", 128, 0, 255);
        const bool inverted = enumParam(node, "mode", 0) == 1;
        const QImage outputImage = thresholdImage(inputImage, threshold, inverted);

        qDebug() << "[ThresholdImage] threshold:" << threshold << "inverted:" << inverted;
        return imageOutput(node, outputImage);
    }
};

class BlurImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Blur Image received an invalid IMAGE input.");
        }

        const int radius = intParam(node, "radius", 2, 1, 64);
        const QImage outputImage = boxBlurImage(inputImage, radius);

        qDebug() << "[BlurImage] radius:" << radius;
        return imageOutput(node, outputImage);
    }
};

class SharpenImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Sharpen Image received an invalid IMAGE input.");
        }

        const double amount = doubleParam(node, "amount", 1.0, 0.0, 5.0);
        const QImage outputImage = sharpenImage(inputImage, amount);

        qDebug() << "[SharpenImage] amount:" << amount;
        return imageOutput(node, outputImage);
    }
};

class BlendImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage baseImage = imageInput(inData, 0);
        const QImage blendImage = imageInput(inData, 1);
        if (baseImage.isNull() || blendImage.isNull()) {
            return runtimeError("Blend Image requires valid base and blend IMAGE inputs.");
        }

        const double opacity = doubleParam(node, "opacity", 0.5, 0.0, 1.0);
        QImage outputImage = baseImage.convertToFormat(QImage::Format_ARGB32_Premultiplied);
        const QImage resizedBlend = blendImage.scaled(baseImage.size(), Qt::IgnoreAspectRatio, Qt::SmoothTransformation)
                                      .convertToFormat(QImage::Format_ARGB32_Premultiplied);

        QPainter painter(&outputImage);
        painter.setOpacity(opacity);
        painter.drawImage(0, 0, resizedBlend);
        painter.end();

        qDebug() << "[BlendImage] Blended opacity:" << opacity;
        return imageOutput(node, outputImage.convertToFormat(QImage::Format_ARGB32));
    }
};

class CompositeImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage backgroundImage = imageInput(inData, 0);
        const QImage foregroundImage = imageInput(inData, 1);
        if (backgroundImage.isNull() || foregroundImage.isNull()) {
            return runtimeError("Composite Image requires valid background and foreground IMAGE inputs.");
        }

        const int x = intParam(node, "x", 0, -16384, 16384);
        const int y = intParam(node, "y", 0, -16384, 16384);
        const double opacity = doubleParam(node, "opacity", 1.0, 0.0, 1.0);

        QImage outputImage = backgroundImage.convertToFormat(QImage::Format_ARGB32_Premultiplied);
        const QImage foreground = foregroundImage.convertToFormat(QImage::Format_ARGB32_Premultiplied);
        QPainter painter(&outputImage);
        painter.setOpacity(opacity);
        painter.drawImage(x, y, foreground);
        painter.end();

        qDebug() << "[CompositeImage] Composited at:" << x << y << "opacity:" << opacity;
        return imageOutput(node, outputImage.convertToFormat(QImage::Format_ARGB32));
    }
};

class ImageToMaskExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage inputImage = imageInput(inData, 0);
        if (inputImage.isNull()) {
            return runtimeError("Image To Mask received an invalid IMAGE input.");
        }

        const QImage mask = inputImage.convertToFormat(QImage::Format_Grayscale8);
        return imageOutput(node, mask, "MASK");
    }
};

class MaskToImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage mask = imageInput(inData, 0);
        if (mask.isNull()) {
            return runtimeError("Mask To Image received an invalid MASK input.");
        }

        const QImage image = mask.convertToFormat(QImage::Format_RGB32);
        return imageOutput(node, image);
    }
};

class SaveImageExecutor : public AbstractNodeExecutor {
public:
    RuntimeResult compute(const NodeData &node, const RuntimeValueList &inData) override
    {
        const QImage image = imageInput(inData, 0);
        if (image.isNull()) {
            return runtimeError("Save Image received an invalid IMAGE input.");
        }

        const QString outputPath = normalizeOutputPath(findParam(node, "filename").value("value", "output.png").toString());

        if (image.save(outputPath)) {
            qDebug() << "[SaveImage] Saved image:" << outputPath;
        } else {
            qWarning() << "[SaveImage] Failed to save image:" << outputPath;
            return runtimeError(QString("Failed to save image: %1").arg(outputPath));
        }

        setPreviewImage(node, image);
        return runtimeOk();
    }
};

} // namespace

QStringList imageExecutorIds()
{
    return kImageExecutorIds;
}

AbstractNodeExecutor *createImageExecutor(const QString &nodeType)
{
    if (nodeType == "LoadImage") {
        return new LoadImageExecutor();
    }
    if (nodeType == "ResizeImage") {
        return new ResizeImageExecutor();
    }
    if (nodeType == "PreviewImage") {
        return new PreviewImageExecutor();
    }
    if (nodeType == "CropImage") {
        return new CropImageExecutor();
    }
    if (nodeType == "RotateImage") {
        return new RotateImageExecutor();
    }
    if (nodeType == "FlipImage") {
        return new FlipImageExecutor();
    }
    if (nodeType == "ConvertColor") {
        return new ConvertColorExecutor();
    }
    if (nodeType == "BrightnessContrast") {
        return new BrightnessContrastExecutor();
    }
    if (nodeType == "GammaCorrection") {
        return new GammaCorrectionExecutor();
    }
    if (nodeType == "InvertImage") {
        return new InvertImageExecutor();
    }
    if (nodeType == "ThresholdImage") {
        return new ThresholdImageExecutor();
    }
    if (nodeType == "BlurImage") {
        return new BlurImageExecutor();
    }
    if (nodeType == "SharpenImage") {
        return new SharpenImageExecutor();
    }
    if (nodeType == "BlendImage") {
        return new BlendImageExecutor();
    }
    if (nodeType == "CompositeImage") {
        return new CompositeImageExecutor();
    }
    if (nodeType == "ImageToMask") {
        return new ImageToMaskExecutor();
    }
    if (nodeType == "MaskToImage") {
        return new MaskToImageExecutor();
    }
    if (nodeType == "SaveImage") {
        return new SaveImageExecutor();
    }
    return nullptr;
}
