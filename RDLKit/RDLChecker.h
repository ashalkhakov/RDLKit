#import <Foundation/Foundation.h>
#import "RDLReport.h"
@class RDLStringTable;

// Static checking of a report without data or layout; an undeclared type is Unknown and never complained about.

typedef NS_ENUM(NSInteger, RDLDiagnosticSeverity) {
  RDLDiagnosticSeverityError = 0,
  // Suspicious or unprovable; a person should look.
  RDLDiagnosticSeverityWarning,
};

@interface RDLDiagnostic : NSObject
@property (nonatomic, assign) RDLDiagnosticSeverity severity;
@property (nonatomic, copy) NSString *message;
// "Body / Textbox 'Total' / Value"
@property (nonatomic, copy) NSString *path;
// nil when about the report, a dataset or a parameter rather than something drawn.
@property (nonatomic, copy) NSString *itemName;
@property (nonatomic, copy) NSString *source;
// "unknown-field", "unknown-function", "arity", "type", "scope", "syntax", "no-data-source", "missing-text".
@property (nonatomic, copy) NSString *rule;
- (NSString *)oneLineDescription;
@end

@interface RDLChecker : NSObject
// In report order; empty does not mean the report is correct.
+ (NSArray<RDLDiagnostic *> *)checkReport:(RDLReport *)report;
// Also warns ("missing-text") on a Strings Lookup key the table lacks.
+ (NSArray<RDLDiagnostic *> *)checkReport:(RDLReport *)report stringTable:(RDLStringTable *)stringTable;
// In the body of `report`, reading the named dataset or else its only one.
+ (NSArray<RDLDiagnostic *> *)checkExpression:(NSString *)source
                                     inReport:(RDLReport *)report
                                  dataSetName:(NSString *)dataSetName;
@end

// The data a report needs, in Objective-C terms (`objcClass`, `objcType`); `rdlType` is the report's declaration.
@interface RDLDataContract : NSObject
// Plain Foundation objects, ready for NSJSONSerialization.
+ (NSDictionary *)contractForReport:(RDLReport *)report;
// Sorted and pretty-printed so it can be committed and diffed.
+ (NSString *)JSONContractForReport:(RDLReport *)report;
@end
