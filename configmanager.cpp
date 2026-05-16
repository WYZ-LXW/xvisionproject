#include "configmanager.h"
#include <QFile>
#include <QDirIterator>
#include <QJsonDocument>
#include <QJsonArray>
#include <QDebug>

ConfigManager::ConfigManager(QObject *parent) : QObject(parent) {
    loadConfig();
}

void ConfigManager::loadConfig() {
    // 路径必须与你的 qrc 前缀对应
    QString path = ":/config/nodes_config.json";

    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        // 如果打开失败，打印出实际尝试读取的路径，方便你查错
        qDebug() << "❌ 无法打开节点配置文件，路径为:" << path;
        return;
    }

    QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    if (doc.isNull()) {
        qDebug() << "❌ JSON 格式错误，请检查 nodes_config.json";
        return;
    }

    m_nodeTypes = doc.array().toVariantList();
    qDebug() << "✅ 成功从资源加载节点配置，分类数量:" << m_nodeTypes.size();
}


// void ConfigManager::loadConfig() {
//     // 先列出现有资源
//     qDebug() << "Searching for JSON in QML module path:";
//     QDirIterator it(":/qt/qml/sizectorcameraproject2", QDirIterator::Subdirectories);
//     while (it.hasNext()) {
//         QString path = it.next();
//         qDebug() << "  " << path;
//         if (path.endsWith(".json")) {
//             qDebug() << "    ✅ Found JSON!" << path;
//         }
//     }

//     // 尝试可能的路径
//     QStringList possiblePaths = {
//         ":/qt/qml/sizectorcameraproject2/nodes_config.json",
//         ":/qt/qml/sizectorcameraproject2/config/nodes_config.json",
//         ":/config/nodes_config.json"
//     };

//     for (const QString& path : possiblePaths) {
//         QFile file(path);
//         if (file.open(QIODevice::ReadOnly)) {
//             qDebug() << "✅ Successfully loaded config from:" << path;
//             QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
//             if (!doc.isNull()) {
//                 m_nodeTypes = doc.array().toVariantList();
//                 qDebug() << "Loaded" << m_nodeTypes.size() << "node types";
//                 return;
//             }
//         }
//     }

//     qDebug() << "❌ Could not find nodes_config.json in any resource path";
// }



QVariantList ConfigManager::getNodeTypes() const {
    return m_nodeTypes;
}
