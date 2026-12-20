import 'json_utils.dart';

/// A driver document from the nested `driver_document` list in the profile
/// payload (`__all__` serializer fields).
class DriverDocument {
  final int id;
  final String? documentType;
  final String documentNo;
  final String? issuedFrom;
  final DateTime? expiryDate;
  final String? fileUrl;
  final String? fileBackUrl;

  const DriverDocument({
    required this.id,
    this.documentType,
    this.documentNo = '',
    this.issuedFrom,
    this.expiryDate,
    this.fileUrl,
    this.fileBackUrl,
  });

  factory DriverDocument.fromJson(Map<String, dynamic> j) => DriverDocument(
        id: jint(j['id']),
        documentType: jstrOrNull(j['document_type']),
        documentNo: jstr(j['document_no']),
        issuedFrom: jstrOrNull(j['document_issued_from']),
        expiryDate: jdate(j['document_expiry_date']),
        fileUrl: jstrOrNull(j['document_file']),
        fileBackUrl: jstrOrNull(j['document_file_back']),
      );
}
