#include "cameracontrol.h"

#include <QElapsedTimer>

CameraControl::CameraControl(QObject *parent)
    : QObject{parent}
{

}

CameraControl::~CameraControl()
{
    closeDevice();
}

void CameraControl::initDevice()
{
    closeDevice();
    QElapsedTimer initTimer;            //
    initTimer.start();

    // 后续考虑异步执行耗时操作

    m_Device = mpapi::MPSizectorS_Factory::GetInstance(mpapi::MPSizectorS_LogMediaType_CallBack);

    m_isDeviceOpened = openDevice();
    if(m_isDeviceOpened == 0) m_isDeviceInited = true;

}


int CameraControl::openDevice()
{
    int choice = -1;
    int deviceCount = 0;
    bool rtv;

    if (!m_Device) {
        return -1;
    }

    if(m_Device->UpdateDeviceList()){
        deviceCount = m_Device->GetDeviceCount();
    }

    if(deviceCount <= 0){
        // 关于Log,考虑封装，而不是使用函数showMessage
        // QMetaObject::invokeMethod(this, "showMessage", Q_ARG(QString, "Not Device Found"));
        // delete m_Device;
        // m_Device = nullptr;
        mpapi::MPSizectorS_Factory::DestructInstance(m_Device);
        m_Device = nullptr;
        m_isDeviceOpened = -1;
        m_isDeviceInited = false;
        return -1;          // 后续考虑枚举返回值 TODO
    }

    // showMessage(QString("发现 %1 个设备").arg(DeviceCount));

    // 打开第一个设备
    choice = 0;
    const auto& devInfo = m_Device->GetDeviceInfo(choice);          // 这里可以考虑添加获取设备信息
    rtv = m_Device->Open(devInfo);

    if(!rtv){
        // QMetaObject::invokeMethod(this, "showMessage", Q_ARG(QString, "Open Device Failed"));
        mpapi::MPSizectorS_Factory::DestructInstance(m_Device);
        m_Device = nullptr;
        m_isDeviceOpened = -1;
        m_isDeviceInited = false;
        return -1;
    }

    // 等待设备就绪
    while((m_Device->GetDeviceState() == mpapi::MPSizectorS_DeviceStateType_Disconnected) ||
           (m_Device->GetDeviceState() == mpapi::MPSizectorS_DeviceStateType_UnderInit)){
        QThread::msleep(500);
    }

    return 0;
}

void CameraControl::closeDevice()
{
    if (!m_Device) {
        m_isDeviceOpened = -1;
        m_isDeviceInited = false;
        m_snapRet = false;
        return;
    }

    if (m_isDeviceOpened == 0) {
        m_Device->Close();
    }

    mpapi::MPSizectorS_Factory::DestructInstance(m_Device);
    m_Device = nullptr;
    m_isDeviceOpened = -1;
    m_isDeviceInited = false;
    m_snapRet = false;
}

int CameraControl::Capture()
{
    initDevice();

    if(!m_isDeviceInited){
        // QMessageBox::warning(this, "警告", "设备未初始化");
        return 0;
    }

    mpapi::MPSizectorS_DataFrameUndefinedStruct frame;
    mpapi::MPSizectorS_DataFormatType frameType;
    m_snapRet = m_Device->Snap(true, &frameType, &frame, 10000);

    return 0;
}
