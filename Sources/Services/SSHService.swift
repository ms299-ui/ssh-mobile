import Foundation
import Citadel
import Crypto
import NIOCore
import NIOSSH

enum SSHServiceError: LocalizedError {
    case missingHost
    case missingUsername
    case missingPrivateKey
    case missingPassword
    case invalidPort
    case keyNeedsPassphrase
    case wrongPassphrase
    case invalidKey(String)
    case unsupportedKeyType(String)
    case notConnected

    var errorDescription: String? {
        switch self {
        case .missingHost:
            return "请填写主机地址"
        case .missingUsername:
            return "请填写用户名"
        case .missingPrivateKey:
            return "请粘贴或导入私钥"
        case .missingPassword:
            return "请填写密码"
        case .invalidPort:
            return "端口必须在 1 到 65535 之间"
        case .keyNeedsPassphrase:
            return "私钥已加密，请填写密钥口令"
        case .wrongPassphrase:
            return "密钥口令错误，或私钥格式不受支持"
        case .invalidKey(let reason):
            return reason
        case .unsupportedKeyType(let type):
            return "暂不支持 \(type) 类型的私钥，请使用 ed25519 或 RSA 私钥"
        case .notConnected:
            return "尚未连接到服务器"
        }
    }
}

enum SSHKeyParser {
    static func authenticationMethod(for connection: Connection) throws -> SSHAuthenticationMethod {
        let username = connection.username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !username.isEmpty else { throw SSHServiceError.missingUsername }

        switch connection.authMethod {
        case .password:
            guard !connection.password.isEmpty else { throw SSHServiceError.missingPassword }
            return .passwordBased(username: username, password: connection.password)

        case .privateKey:
            let keyText = normalize(connection.privateKey)
            guard !keyText.isEmpty else { throw SSHServiceError.missingPrivateKey }
            let passphrase = connection.passphrase.isEmpty ? nil : Data(connection.passphrase.utf8)

            let keyType: SSHKeyType
            do {
                keyType = try SSHKeyDetection.detectPrivateKeyType(from: keyText)
            } catch {
                throw SSHServiceError.invalidKey("无法识别私钥格式，请粘贴 OpenSSH 格式私钥（-----BEGIN OPENSSH PRIVATE KEY-----）")
            }

            let encrypted = isEncrypted(keyText)
            if encrypted && passphrase == nil {
                throw SSHServiceError.keyNeedsPassphrase
            }

            do {
                switch keyType {
                case .ed25519:
                    let key = try Curve25519.Signing.PrivateKey(sshEd25519: keyText, decryptionKey: passphrase)
                    return .ed25519(username: username, privateKey: key)
                case .rsa:
                    let key = try Insecure.RSA.PrivateKey(sshRsa: keyText, decryptionKey: passphrase)
                    return .rsa(username: username, privateKey: key)
                default:
                    throw SSHServiceError.unsupportedKeyType(keyType.description)
                }
            } catch let error as SSHServiceError {
                throw error
            } catch {
                if encrypted {
                    throw SSHServiceError.wrongPassphrase
                }
                throw SSHServiceError.invalidKey("私钥解析失败：\(error)")
            }
        }
    }

    static func normalize(_ raw: String) -> String {
        var text = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let beginMarker = "-----BEGIN OPENSSH PRIVATE KEY-----"
        let endMarker = "-----END OPENSSH PRIVATE KEY-----"
        if let start = text.range(of: beginMarker),
           let end = text.range(of: endMarker, range: start.upperBound..<text.endIndex) {
            text = String(text[start.lowerBound..<end.upperBound])
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isEncrypted(_ keyText: String) -> Bool {
        let base64 = keyText
            .components(separatedBy: "\n")
            .filter { !$0.hasPrefix("-----") }
            .joined()
        guard let data = Data(base64Encoded: base64) else { return false }
        let bytes = [UInt8](data)
        let magic = Array("openssh-key-v1".utf8) + [0]
        guard bytes.count > magic.count + 4, Array(bytes[0..<magic.count]) == magic else { return false }
        var offset = magic.count
        let length = (Int(bytes[offset]) << 24) | (Int(bytes[offset + 1]) << 16) | (Int(bytes[offset + 2]) << 8) | Int(bytes[offset + 3])
        offset += 4
        guard length >= 0, offset + length <= bytes.count else { return false }
        let cipher = String(decoding: bytes[offset..<(offset + length)], as: UTF8.self)
        return cipher != "none"
    }
}

enum SSHErrorDescriber {
    static func describe(_ error: Error) -> String {
        if let error = error as? SSHServiceError {
            return error.errorDescription ?? "\(error)"
        }
        if error is AuthenticationFailed {
            return "认证失败：用户名、私钥或密码不正确"
        }
        if let error = error as? SSHClientError {
            switch error {
            case .allAuthenticationOptionsFailed:
                return "认证失败：服务器拒绝了所有认证方式"
            case .unsupportedPrivateKeyAuthentication:
                return "服务器不支持私钥认证"
            case .unsupportedPasswordAuthentication:
                return "服务器不支持密码认证"
            case .channelCreationFailed:
                return "无法创建 SSH 会话通道"
            default:
                return "SSH 错误：\(error)"
            }
        }
        if let error = error as? CitadelError {
            switch error {
            case .unauthorized:
                return "认证失败：没有权限"
            case .channelCreationFailed:
                return "无法创建 SSH 会话通道"
            default:
                return "SSH 错误：\(error)"
            }
        }
        if error is InvalidOpenSSHKey {
            return "私钥格式无效"
        }
        if let error = error as? ChannelError {
            return "网络错误：\(error)"
        }
        if let error = error as? IOError {
            return "网络错误：\(error)"
        }
        if error is CancellationError {
            return "已取消"
        }
        return error.localizedDescription
    }
}
