#include "blobuploader.h"

#include <QFile>
#include <QFileInfo>
#include <QUrl>
#include <QNetworkRequest>
#include <QDebug>

BlobUploader::BlobUploader(QObject *parent)
    : QObject(parent)
    , m_progress(0)
    , m_networkManager(new QNetworkAccessManager(this))
    , m_reply(nullptr)
{
}

BlobUploader::~BlobUploader()
{
    if (m_reply) {
        m_reply->disconnect();
        m_reply->deleteLater();
        m_reply = nullptr;
    }
}

void BlobUploader::setFile(const QString &file)
{
    if (m_file != file) {
        m_file = file;
        emit fileChanged();
    }
}

void BlobUploader::setMimeType(const QString &mimeType)
{
    if (m_mimeType != mimeType) {
        m_mimeType = mimeType;
        emit mimeTypeChanged();
    }
}

void BlobUploader::setUploadUrl(const QString &url)
{
    if (m_uploadUrl != url) {
        m_uploadUrl = url;
        emit uploadUrlChanged();
    }
}

void BlobUploader::setAuthToken(const QString &token)
{
    if (m_authToken != token) {
        m_authToken = token;
        emit authTokenChanged();
    }
}

void BlobUploader::upload()
{
    if (m_reply) {
        m_reply->disconnect();
        m_reply->deleteLater();
        m_reply = nullptr;
    }

    m_progress = 0;
    emit progressChanged();

    // Convert file:// URL to local path
    QString localPath = QUrl(m_file).toLocalFile();
    if (localPath.isEmpty()) {
        localPath = m_file;
    }

    QFile file(localPath);
    if (!file.open(QIODevice::ReadOnly)) {
        qWarning() << "BlobUploader: Cannot open file:" << localPath;
        emit failure(-1, tr("Cannot open file: %1").arg(localPath));
        return;
    }

    QByteArray fileData = file.readAll();
    file.close();

    if (fileData.isEmpty()) {
        qWarning() << "BlobUploader: File is empty:" << localPath;
        emit failure(-1, tr("File is empty: %1").arg(localPath));
        return;
    }

    qDebug() << "BlobUploader: Uploading" << fileData.size() << "bytes to" << m_uploadUrl;

    QUrl uploadUrl(m_uploadUrl);
    QNetworkRequest request(uploadUrl);
    request.setHeader(QNetworkRequest::ContentTypeHeader, m_mimeType);
    request.setRawHeader("Authorization", QString("Bearer %1").arg(m_authToken).toUtf8());

    m_reply = m_networkManager->post(request, fileData);

    connect(m_reply, &QNetworkReply::uploadProgress, this, &BlobUploader::onUploadProgress);
    connect(m_reply, &QNetworkReply::finished, this, &BlobUploader::onFinished);
    connect(m_reply, SIGNAL(error(QNetworkReply::NetworkError)),
            this, SLOT(onError(QNetworkReply::NetworkError)));
}

void BlobUploader::onUploadProgress(qint64 bytesSent, qint64 bytesTotal)
{
    if (bytesTotal > 0) {
        m_progress = static_cast<qreal>(bytesSent) / static_cast<qreal>(bytesTotal);
        emit progressChanged();
    }
}

void BlobUploader::onFinished()
{
    if (!m_reply) return;

    int statusCode = m_reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    QByteArray response = m_reply->readAll();

    qDebug() << "BlobUploader: Response status:" << statusCode;

    if (statusCode >= 200 && statusCode < 300) {
        m_progress = 1.0;
        emit progressChanged();
        emit success(QString::fromUtf8(response));
    } else {
        emit failure(statusCode, QString::fromUtf8(response));
    }

    m_reply->deleteLater();
    m_reply = nullptr;
}

void BlobUploader::onError(QNetworkReply::NetworkError error)
{
    Q_UNUSED(error)
    if (m_reply) {
        qWarning() << "BlobUploader: Network error:" << m_reply->errorString();
        emit failure(-1, m_reply->errorString());
    }
}
