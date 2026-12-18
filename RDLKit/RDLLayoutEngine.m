/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// RDLLayoutEngine, which renders a report into pages, each render an
// RDLLayoutSession.
#import "RDLLayoutEngine.h"
#import "RDLReport.h"
#import "RDLExpression.h"
#import <math.h>
#import "RDLTextAttributes.h"
#import "RDLMarkup.h"
#import "RDLCode.h"
#import "RDLParameterValues.h"
#import "RDLDataProvider.h"
#import "RDLLayoutInternal.h"

@implementation RDLRenderEnvironment
@end

@implementation RDLTablixCellInst
@end

@implementation RDLRowPiece
@end

@implementation RDLLineSpan
@end

@implementation RDLTablixInst
- (instancetype)init {
  self = [super init];
  if (self)
    _recursionLevel = -1; // see RDLEvalScope
  return self;
}
@end

@implementation RDLColHeaderNode
@end

@implementation RDLColPlanEntry
@end

@implementation RDLChartBuckets
- (instancetype)init {
  self = [super init];
  if (self) {
    _keys = [NSMutableArray array];
    _rows = [NSMutableDictionary dictionary];
    _labels = [NSMutableDictionary dictionary];
    _paths = [NSMutableDictionary dictionary];
  }
  return self;
}
@end

@implementation RDLRecursiveNode
@end

@implementation RDLBodySpot
@end

@implementation RDLLayoutEngine
+ (NSArray *)rowsOfDataSet:(RDLDataSet *)dataSet filteredInScope:(RDLEvalScope *)scope {
  if (dataSet.rows == nil)
    return nil;
  RDLDataSet *was = scope.dataSet;
  scope.dataSet = dataSet;
  NSArray *rows = RDLApplyFilters(dataSet.rows, dataSet.filters, scope);
  scope.dataSet = was;
  return rows;
}

+ (RDLLaidOutChart *)laidOutChart:(RDLChart *)chart
                         inReport:(RDLReport *)report
                      paramValues:(NSDictionary<NSString *, NSString *> *)params {
  RDLLaidOutChart *out = [[RDLLaidOutChart alloc] init];
  if (chart == nil)
    return out;
  RDLEvalScope *scope = [[RDLEvalScope alloc] init];
  scope.report = report;
  scope.paramValues = params;
  RDLApplyReportLanguage(scope, report);
  RDLLayOutChart(chart, out, scope);
  out.w = chart.width;
  out.h = chart.height;
  return out;
}

+ (NSArray<RDLLaidOutPage *> *)pagesForReport:(RDLReport *)report
                                  paramValues:(NSDictionary<NSString *, NSString *> *)params {
  return [self pagesForReport:report paramValues:params userLanguage:nil];
}

+ (NSArray<RDLLaidOutPage *> *)pagesForReport:(RDLReport *)report
                                  paramValues:(NSDictionary<NSString *, NSString *> *)params
                                 userLanguage:(NSString *)userLanguage {
  RDLRenderEnvironment *environment = [[RDLRenderEnvironment alloc] init];
  environment.userLanguage = userLanguage;
  return [self pagesForReport:report paramValues:params environment:environment];
}

+ (NSArray<RDLLaidOutPage *> *)pagesForReport:(RDLReport *)report
                                  paramValues:(NSDictionary<NSString *, NSString *> *)params
                                  environment:(RDLRenderEnvironment *)environment {
  return [[[RDLLayoutSession alloc] initWithReport:report paramValues:params environment:environment] pages];
}

@end
