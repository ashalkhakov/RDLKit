/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Every place in a report that refers to another thing by name, so renaming a report item can follow it.
#import <Foundation/Foundation.h>
#import "RDLReport.h"

typedef NS_ENUM(NSInteger, RDLReferenceSiteKind) {
  RDLReferenceSiteKindUnspecified = 0,
  RDLReferenceSiteKindExpression,
  RDLReferenceSiteKindToggleItem,
};

@interface RDLReferenceSite : NSObject
@property (nonatomic, readonly) RDLReferenceSiteKind kind;
@property (nonatomic, readonly, strong) id owner;
@property (nonatomic, readonly, copy) NSString *key;
// A value in a list or dictionary is put back by giving the owner a new list or dictionary.
- (id)value;
- (void)setValue:(id)value;
// nil when nothing here refers to that item.
- (id)valueRenamingReportItem:(NSString *)name to:(NSString *)newName;
@end

@interface RDLReport (RDLReferenceSites)
// Found by walking the model's stored properties; another report's definition and data are not walked.
- (NSArray<RDLReferenceSite *> *)referenceSites;
@end
