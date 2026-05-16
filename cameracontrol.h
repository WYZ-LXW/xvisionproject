#ifndef CAMERACONTROL_H
#define CAMERACONTROL_H

#include <QObject>
#include <QThread>

#include "MPSizectorS_API.h"
#include "MPSizectorS_Utils.h"

// using namespace mpapi;

class CameraControl : public QObject
{
    Q_OBJECT
public:
    explicit CameraControl(QObject *parent = nullptr);

public:
    // Q_PROPERTY(type name READ name WRITE setName NOTIFY nameChanged FINAL)

    Q_INVOKABLE int openDevices(){return Capture();}

private:
    mpapi::IMPSizectorS* m_Device=nullptr;

    int m_isDeviceOpened;
    bool m_isDeviceInited;
    bool m_snapRet;

private:
    void initDevice();
    int openDevice();
    void closeDevice();
    int Capture();

signals:
};

#endif // CAMERACONTROL_H
