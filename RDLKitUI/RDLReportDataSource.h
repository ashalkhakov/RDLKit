/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>

@class RDLReport;

// Asked before every render (first show, Refresh, each parameter change); nil leaves a dataset to the report.
@protocol RDLReportDataSource <NSObject>
// An NSArray of KVC rows keyed by DataField name, a JSON array string, or nil. `parameters` are this render's values, defaults included.
- (id)rowsForDataSet:(NSString *)dataSetName
            inReport:(RDLReport *)report
          parameters:(NSDictionary<NSString *, id> *)parameters;
@end
