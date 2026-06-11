//
//  VideoRecorder.swift
//  WXR Browser
//
//  Created by KIST on 2025/03/27.
//  Copyright © 2025 WRL. All rights reserved.
//
import Foundation
import AVFoundation

class VideoRecorder {
    enum State {
        case idle
        case recording
        case finished
        case failed(Error?)
    }

    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?

    private var frameCount: Int64 = 0
    private var fps: Int32
    private var startTime: CMTime { CMTimeMake(value: 0, timescale: fps) }

    private(set) var outputURL: URL
    private(set) var state: State = .idle
    
    init(baseFileName: String = "recorded_video", width: CGFloat, height: CGFloat, fps: Int) throws {
        self.fps = Int32(fps)
        self.outputURL = VideoRecorder.makeNextAvailableFileURL(baseName: baseFileName, fileExtension: "mov")
        try prepareWriter(width: width, height: height)
    }

    private func prepareWriter(width: CGFloat, height: CGFloat) throws {
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)

        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ])
        input.expectsMediaDataInRealTime = true

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)

        self.writer = writer
        self.input = input
        self.adaptor = adaptor
    }

    func start() {
        guard state == .idle else { return }
        writer?.startWriting()
        writer?.startSession(atSourceTime: startTime)
        state = .recording
        print("start recording at \(outputURL.lastPathComponent)")
    }

    func append(pixelBuffer: CVPixelBuffer) {
        guard state == .recording,
              let input = input,
              input.isReadyForMoreMediaData,
              let adaptor = adaptor else { return }

        let pts = CMTimeMake(value: frameCount, timescale: fps)
        let success = adaptor.append(pixelBuffer, withPresentationTime: pts)
        if success {
            frameCount += 1
        } else {
            print("append failed at frame \(frameCount)")
        }
    }

    func stop(completion: @escaping (URL?) -> Void) {
        guard state == .recording,
              let writer = writer,
              let input = input else {
            completion(nil)
            return
        }

        state = .finished
        input.markAsFinished()

        if writer.status != .writing {
            print("Writer error state: \(writer.status.rawValue), \(writer.error?.localizedDescription ?? "unknown")")
            state = .failed(writer.error)
            completion(nil)
            return
        }

        writer.finishWriting { [outputURL] in
            if writer.status == .completed {
                print("successfully recorded: \(outputURL.lastPathComponent)")
                completion(outputURL)
            } else {
                print("recording failed: \(writer.status.rawValue)")
                self.state = .failed(writer.error)
                completion(nil)
            }
        }
    }
    
    func uploadToServer(fileURL: URL, serverURL: URL) {
        let boundary = UUID().uuidString
        var request = URLRequest(url: serverURL)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        
        var body = Data()
        let filename = fileURL.lastPathComponent
        let mimetype = "video/quicktime"
        
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimetype)\r\n\r\n".data(using: .utf8)!)
        body.append((try? Data(contentsOf: fileURL)) ?? Data())
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        
        URLSession.shared.uploadTask(with: request, from: body) { data, response, error in
            if let error = error {
                print("업로드 실패: \(error.localizedDescription)")
                return
            }
            if let res = response as? HTTPURLResponse {
                print("업로드 완료: \(res.statusCode)")
            }
        }.resume()
    }

    static func makeNextAvailableFileURL(baseName: String, fileExtension: String) -> URL {
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        var fileURL = documentsURL.appendingPathComponent("\(baseName).\(fileExtension)")
        var counter = 1
        while FileManager.default.fileExists(atPath: fileURL.path) {
            fileURL = documentsURL.appendingPathComponent("\(baseName)_\(counter).\(fileExtension)")
            counter += 1
        }
        return fileURL
    }
}

// MARK: - Equatable 구현
extension VideoRecorder.State: Equatable {
    static func == (lhs: VideoRecorder.State, rhs: VideoRecorder.State) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle), (.recording, .recording), (.finished, .finished):
            return true
        case (.failed, .failed):
            return true // 에러 비교는 생략
        default:
            return false
        }
    }
}

import VideoToolbox

class VideoFrameEncoder {
    private var compressionSession: VTCompressionSession?
    private let width: Int
    private let height: Int
    private let fps: Int
    private let fileHandle: FileHandle
    private let outputURL: URL
    private var didWriteParameterSets = false
    
    private var encodedFrameCount = 0
    private var writtenFrameCount = 0
    private var droppedFrameCount = 0

    init(width: Int, height: Int, fps: Int, outputURL: URL) throws {
        self.width = width
        self.height = height
        self.fps = fps
        self.outputURL = outputURL

        // 비어있는 파일 생성 및 핸들 열기
        FileManager.default.createFile(atPath: outputURL.path, contents: nil, attributes: nil)
        guard let handle = try? FileHandle(forWritingTo: outputURL) else {
            throw NSError(domain: "VideoFrameEncoder", code: -1, userInfo: [NSLocalizedDescriptionKey: "파일 핸들을 열 수 없음"])
        }
        self.fileHandle = handle

        try setupSession()
    }

    private func setupSession() throws {
        let status = VTCompressionSessionCreate(allocator: nil,
                                                width: Int32(width),
                                                height: Int32(height),
                                                codecType: kCMVideoCodecType_H264,
                                                encoderSpecification: nil,
                                                imageBufferAttributes: nil,
                                                compressedDataAllocator: nil,
                                                outputCallback: compressionCallback,
                                                refcon: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque()),
                                                compressionSessionOut: &compressionSession)

        guard status == noErr else {
            throw NSError(domain: "VideoFrameEncoder", code: Int(status), userInfo: [NSLocalizedDescriptionKey: "압축 세션 생성 실패"])
        }
        
        VTSessionSetProperty(compressionSession!, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(compressionSession!, key: kVTCompressionPropertyKey_AverageBitRate, value: NSNumber(value: 12_000_000))
        VTSessionSetProperty(compressionSession!, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: NSNumber(value: fps))
        VTSessionSetProperty(compressionSession!, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: NSNumber(value: fps))
        
        VTSessionSetProperty(compressionSession!,
                             key: "IncludeParameterSets" as CFString,
                             value: kCFBooleanTrue)
        VTSessionSetProperty(compressionSession!,
                             key: kVTCompressionPropertyKey_AllowFrameReordering,
                             value: kCFBooleanFalse)
        VTSessionSetProperty(compressionSession!,
                             key: kVTCompressionPropertyKey_AllowOpenGOP,
                             value: kCFBooleanFalse)

        VTCompressionSessionPrepareToEncodeFrames(compressionSession!)
    }

    func append(pixelBuffer: CVPixelBuffer, presentationTimeStamp: CMTime) {
        let status = VTCompressionSessionEncodeFrame(compressionSession!,
                                                     imageBuffer: pixelBuffer,
                                                     presentationTimeStamp: presentationTimeStamp,
                                                     duration: .invalid,
                                                     frameProperties: nil,
                                                     sourceFrameRefcon: nil,
                                                     infoFlagsOut: nil)
    }
    
    func finish(completion: @escaping () -> Void) {
        print("[Encoder] Finish called")
        VTCompressionSessionCompleteFrames(compressionSession!, untilPresentationTimeStamp: .invalid)
        VTCompressionSessionInvalidate(compressionSession!)
        compressionSession = nil
        
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
            self.fileHandle.closeFile()
            completion()
        }
    }
    
    public var outputFileURL: URL {
        return outputURL
    }
    
    private let compressionCallback: VTCompressionOutputCallback = { refCon, _, status, _, sampleBuffer in
        guard let sampleBuffer = sampleBuffer,
              status == noErr,
              CMSampleBufferDataIsReady(sampleBuffer) else { return }
        
        let encoder: VideoFrameEncoder = Unmanaged.fromOpaque(refCon!).takeUnretainedValue()
        
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: true)
        var isKeyFrame = false
        if let attachments = attachments as? [[CFString: Any]],
           let firstAttachment = attachments.first {
            isKeyFrame = !(firstAttachment[kCMSampleAttachmentKey_NotSync] as? Bool ?? false)
        }

        if isKeyFrame && !encoder.didWriteParameterSets {
            // SPS/PPS 추출
            if let format = CMSampleBufferGetFormatDescription(sampleBuffer) {
                var sps: UnsafePointer<UInt8>?
                var spsSize: Int = 0
                var pps: UnsafePointer<UInt8>?
                var ppsSize: Int = 0
                var count: Int = 0
                
                CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format,
                                                                   parameterSetIndex: 0,
                                                                   parameterSetPointerOut: &sps,
                                                                   parameterSetSizeOut: &spsSize,
                                                                   parameterSetCountOut: &count,
                                                                   nalUnitHeaderLengthOut: nil
                )
                CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format,
                                                                   parameterSetIndex: 1,
                                                                   parameterSetPointerOut: &pps,
                                                                   parameterSetSizeOut: &ppsSize,
                                                                   parameterSetCountOut: &count,
                                                                   nalUnitHeaderLengthOut: nil)
                
                let startCode: [UInt8] = [0, 0, 0, 1]
                
                if let sps = sps, spsSize > 0 {
                    encoder.fileHandle.write(Data(startCode))
                    encoder.fileHandle.write(Data(bytes: sps, count: spsSize))
                }
                
                if let pps = pps, ppsSize > 0 {
                    encoder.fileHandle.write(Data(startCode))
                    encoder.fileHandle.write(Data(bytes: pps, count: ppsSize))
                }
                
                encoder.didWriteParameterSets = true
            }
        }
        
        if let dataBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) {
            var length: Int = 0
            var dataPointer: UnsafeMutablePointer<Int8>?

            let status = CMBlockBufferGetDataPointer(dataBuffer,
                                                     atOffset: 0,
                                                     lengthAtOffsetOut: nil,
                                                     totalLengthOut: &length,
                                                     dataPointerOut: &dataPointer)
            if status == kCMBlockBufferNoErr, let pointer = dataPointer {
                var offset = 0
                while offset + 4 <= length {
                    let nalLengthPtr = UnsafeRawPointer(pointer + offset)
                    let nalLength = nalLengthPtr.load(as: UInt32.self).bigEndian
                    offset += 4
                    
                    guard offset + Int(nalLength) <= length else { break }
                    
                    let nalUnitPtr = UnsafeRawPointer(pointer + offset)
                    let nalData = Data(bytes: nalUnitPtr, count: Int(nalLength))
                    offset += Int(nalLength)
                    
                    let startCode: [UInt8] = [0, 0, 0, 1]
                    encoder.fileHandle.write(Data(startCode))
                    encoder.fileHandle.write(nalData)
                }
            }
        }
    }
    
    func uploadToServer(fileURL: URL, serverURL: URL) {
        let boundary = UUID().uuidString
        var request = URLRequest(url: serverURL)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        
        let filename = fileURL.lastPathComponent
        let mimetype = "video/h264"
        
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimetype)\r\n\r\n".data(using: .utf8)!)
        body.append((try? Data(contentsOf: fileURL)) ?? Data())
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        
        URLSession.shared.uploadTask(with: request, from: body) { data, response, error in
            if let error = error {
                print("업로드 실패: \(error.localizedDescription)")
                return
            }
            if let res = response as? HTTPURLResponse {
                print("업로드 완료: \(res.statusCode)")
            }
        }.resume()
    }
    
    func uploadFileInChunks(fileURL: URL, serverURL: URL, chunkSize: Int = 10 * 1024 * 1024, progressHandler: ((Double) -> Void)? = nil) {
        guard let fileHandle = try? FileHandle(forReadingFrom: fileURL) else {
            print("Failed to open file handle")
            return
        }

        let fileSize = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? Int64) ?? 0
        let totalChunks = Int(ceil(Double(fileSize) / Double(chunkSize)))

        func uploadChunk(index: Int) {
            if index >= totalChunks {
                print("All chunks uploaded")
                try? fileHandle.close()
                return
            }

            let offset = Int64(index * chunkSize)
            let length = min(chunkSize, Int(fileSize - offset))

            fileHandle.seek(toFileOffset: UInt64(offset))
            let data = fileHandle.readData(ofLength: length)

            var request = URLRequest(url: serverURL)
            request.httpMethod = "POST"
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            request.setValue("\(index)", forHTTPHeaderField: "X-Chunk-Index")
            request.setValue("\(totalChunks)", forHTTPHeaderField: "X-Total-Chunks")
            request.setValue(fileURL.lastPathComponent, forHTTPHeaderField: "X-Filename")

            let task = URLSession.shared.uploadTask(with: request, from: data) { _, _, error in
                if let error = error {
                    print("Chunk \(index) upload failed: \(error.localizedDescription)")
                    return
                }

                print("Chunk \(index + 1)/\(totalChunks) uploaded successfully")
                let progress = Double(index + 1) / Double(totalChunks)
                progressHandler?(progress)

                // 다음 조각 업로드 시작
                uploadChunk(index: index + 1)
            }

            task.resume()
        }
        // 처음부터 시작
        uploadChunk(index: 0)
    }
}

class UploadDelegate: NSObject, URLSessionTaskDelegate {
    private let totalBytes: Int64
    private let progressHandler: ((Double) -> Void)?

    init(totalBytes: Int64, progressHandler: ((Double) -> Void)?) {
        self.totalBytes = totalBytes
        self.progressHandler = progressHandler
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64,
                    totalBytesExpectedToSend: Int64) {
        print("[UploadDelegate] 전송 중... \(totalBytesSent)/\(totalBytesExpectedToSend)")
        let progress = Double(totalBytesSent) / Double(totalBytes)
        progressHandler?(progress)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            print("업로드 실패: \(error.localizedDescription)")
        } else {
            print("업로드 완료")
        }
    }
}
