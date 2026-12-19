#import <Foundation/Foundation.h>
#import "RDLExpression.h"
@class RDLReport;
@class RDLLaidOutPage;

@class RDLChart;
@class RDLLaidOutChart;
@class RDLDataSet;
@class RDLDataBinder;
@class RDLStringTable;

// Unset values are this machine's own: its culture, the account running the report, the preview.
@interface RDLRenderEnvironment : NSObject
@property (nonatomic, copy) NSString *userLanguage;
@property (nonatomic, copy) NSString *userID;
@property (nonatomic, assign) RDLRenderFormat renderFormat;
// nil reads only an absolute path.
@property (nonatomic, strong) RDLDataBinder *documentBinder;
// nil leaves the RDLStringTableDataSetName dataset to its own data source.
@property (nonatomic, strong) RDLStringTable *stringTable;
@end

@interface RDLLayoutEngine : NSObject
+ (NSArray<RDLLaidOutPage *> *)pagesForReport:(RDLReport *)report
                                  paramValues:(NSDictionary<NSString *, NSString *> *)params;
// nil `userLanguage` means this machine's; a report that names its own Language is unaffected.
+ (NSArray<RDLLaidOutPage *> *)pagesForReport:(RDLReport *)report
                                  paramValues:(NSDictionary<NSString *, NSString *> *)params
                                 userLanguage:(NSString *)userLanguage;
+ (NSArray<RDLLaidOutPage *> *)pagesForReport:(RDLReport *)report
                                  paramValues:(NSDictionary<NSString *, NSString *> *)params
                                  environment:(RDLRenderEnvironment *)environment;
// Used by the designer canvas so what is on screen is what gets exported.
+ (RDLLaidOutChart *)laidOutChart:(RDLChart *)chart
                         inReport:(RDLReport *)report
                      paramValues:(NSDictionary<NSString *, NSString *> *)params;
// nil when the dataset has never been given rows.
+ (NSArray *)rowsOfDataSet:(RDLDataSet *)dataSet filteredInScope:(RDLEvalScope *)scope;
@end
