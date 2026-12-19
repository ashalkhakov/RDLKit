/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"
#import "RDLTablixStructure.h"

@class RDLEditingContext;

// Modal panel for Report Builder's Group Properties, edited as a copy; OK applies as one undo step.
@interface RDLGroupPropertiesEditor : NSObject

// YES when accepted.
+ (BOOL)runForGroup:(RDLTablixMember *)group
               axis:(RDLTablixAxis)axis
           ofTablix:(RDLTablix *)tablix
            context:(RDLEditingContext *)context;

// Built but not shown, for checks. nil for a member that is not a group of that tablix.
+ (instancetype)editorForGroup:(RDLTablixMember *)group
                          axis:(RDLTablixAxis)axis
                      ofTablix:(RDLTablix *)tablix
                       context:(RDLEditingContext *)context;

@property (nonatomic, copy) NSString *name;
@property (nonatomic, readonly, strong) NSMutableArray<NSString *> *expressions;
@property (nonatomic, copy) NSArray<RDLFilter *> *filters;
@property (nonatomic, copy) NSArray<RDLSortExpression *> *sortExpressions;
@property (nonatomic, copy) NSArray<RDLVariable *> *variables;

- (void)addExpression:(id)sender;
- (void)removeExpression:(id)sender;
- (void)editFilters:(id)sender;
- (void)editSorting:(id)sender;
- (void)editVariables:(id)sender;

// NO, changing nothing, when the editor refuses (duplicate name, a parent group grouping on nothing); nothing recorded when unchanged.
- (BOOL)apply;
@end
