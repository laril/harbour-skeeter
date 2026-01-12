#ifndef BLOBUPLOADER_H
#define BLOBUPLOADER_H

#include <QObject>
#include <QString>
#include <QNetworkAccessManager>
#include <QNetworkReply>

class BlobUploader : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString file READ file WRITE setFile NOTIFY fileChanged)
    Q_PROPERTY(QString mimeType READ mimeType WRITE setMimeType NOTIFY mimeTypeChanged)
    Q_PROPERTY(QString uploadUrl READ uploadUrl WRITE setUploadUrl NOTIFY uploadUrlChanged)
    Q_PROPERTY(QString authToken READ authToken WRITE setAuthToken NOTIFY authTokenChanged)
    Q_PROPERTY(qreal progress READ progress NOTIFY progressChanged)

public:
    explicit BlobUploader(QObject *parent = nullptr);
    ~BlobUploader();

    QString file() const { return m_file; }
    void setFile(const QString &file);

    QString mimeType() const { return m_mimeType; }
    void setMimeType(const QString &mimeType);

    QString uploadUrl() const { return m_uploadUrl; }
    void setUploadUrl(const QString &url);

    QString authToken() const { return m_authToken; }
    void setAuthToken(const QString &token);

    qreal progress() const { return m_progress; }

    Q_INVOKABLE void upload();

signals:
    void fileChanged();
    void mimeTypeChanged();
    void uploadUrlChanged();
    void authTokenChanged();
    void progressChanged();
    void success(const QString &response);
    void failure(int status, const QString &message);

private slots:
    void onUploadProgress(qint64 bytesSent, qint64 bytesTotal);
    void onFinished();
    void onError(QNetworkReply::NetworkError error);

private:
    QString m_file;
    QString m_mimeType;
    QString m_uploadUrl;
    QString m_authToken;
    qreal m_progress;
    QNetworkAccessManager *m_networkManager;
    QNetworkReply *m_reply;
};

#endif // BLOBUPLOADER_H
