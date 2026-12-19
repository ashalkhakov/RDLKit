#import <Foundation/Foundation.h>
#import "RDLReport.h"

// One parser per parse: it holds that parse's notes, so parses may run at once.
@interface RDLParser : NSObject
- (RDLReport *)reportFromXMLString:(NSString *)xml error:(NSError **)error;
+ (RDLReport *)reportFromXMLString:(NSString *)xml error:(NSError **)error;
@end

@interface RDLWriter : NSObject
// Inches by default, as in RDL.
@property (nonatomic, assign) RDLReportUnit unit;
- (instancetype)initWithUnit:(RDLReportUnit)unit;
- (NSString *)XMLStringFromReport:(RDLReport *)report;
+ (NSString *)XMLStringFromReport:(RDLReport *)report;
@end
