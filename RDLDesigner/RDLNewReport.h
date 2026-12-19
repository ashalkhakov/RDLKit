#import <AppKit/AppKit.h>
#import "RDLKit.h"

typedef NS_ENUM(NSInteger, RDLNewReportSource) {
  RDLNewReportSourceUnspecified = 0,
  RDLNewReportSourceBlank,
  RDLNewReportSourceWordDocument,
};

// `report` is nil exactly when `error` is set.
@interface RDLNewReportOutcome : NSObject
@property (nonatomic, readonly, strong) RDLReport *report;
@property (nonatomic, readonly, assign) RDLNewReportSource source;
@property (nonatomic, readonly, copy) NSArray<NSString *> *notes;
@property (nonatomic, readonly, copy) NSArray<RDLDiagnostic *> *problems;
@property (nonatomic, readonly, strong) NSError *error;

- (NSString *)summary;
- (NSString *)details;
@end

// The new-report wizard's logic, without UI.
@interface RDLNewReport : NSObject
+ (RDLNewReportOutcome *)blankReport;
// Never raises: an unreadable file comes back as an outcome carrying the error.
+ (RDLNewReportOutcome *)reportFromWordDocumentAtURL:(NSURL *)url;
+ (NSArray<NSString *> *)wordDocumentExtensions;
@end
