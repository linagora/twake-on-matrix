import 'dart:async';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/model/file_info/file_info.dart';
import 'package:twake_chat/utils/manager/upload_manager/converters/cancel_token_converter.dart';
import 'package:twake_chat/utils/manager/upload_manager/converters/stream_controller_converter.dart';
import 'package:twake_chat/utils/manager/upload_manager/models/upload_caption_info.dart';
import 'package:twake_chat/utils/manager/upload_manager/models/upload_info.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:matrix/matrix.dart';

part 'upload_file_info.g.dart';

@JsonSerializable(
  converters: [StreamControllerConverter(), CancelTokenConverter()],
  explicitToJson: true,
)
class UploadFileInfo extends UploadInfo {
  final StreamController<Either<Failure, Success>> uploadStateStreamController;
  final CancelToken cancelToken;
  final DateTime createdAt;
  UploadCaptionInfo? captionInfo;
  String? inReplyToEventId;
  final String? batchId;
  final String? threadRootEventId;
  final String? threadLastEventId;
  bool isFailed;
  FileInfo? fileInfo;
  @JsonKey(includeToJson: false, includeFromJson: false)
  MatrixFile? matrixFile;
  @JsonKey(includeToJson: false, includeFromJson: false)
  MatrixImageFile? thumbnail;
  int? shrinkImageMaxDimension;
  // A copy made for this send, removed once it is sent.
  final bool copiedForSend;

  UploadFileInfo({
    required super.txid,
    required this.createdAt,
    required this.uploadStateStreamController,
    required this.cancelToken,
    this.captionInfo,
    this.inReplyToEventId,
    this.batchId,
    this.threadRootEventId,
    this.threadLastEventId,
    this.isFailed = false,
    this.fileInfo,
    this.matrixFile,
    this.thumbnail,
    this.shrinkImageMaxDimension,
    this.copiedForSend = false,
  });

  factory UploadFileInfo.fromJson(Map<String, dynamic> json) =>
      _$UploadFileInfoFromJson(json);

  Map<String, dynamic> toJson() => _$UploadFileInfoToJson(this);
}
