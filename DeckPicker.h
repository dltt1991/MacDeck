#pragma once
#import <UIKit/UIKit.h>
#import "DeckStyle.h"

// This search field is local to the launcher. It never forwards text to the Mac.
@interface DeckPicker:UIView<UITableViewDataSource,UITableViewDelegate,UITextFieldDelegate>
@property UIView *panel;
@property UITextField *filter;
@property UITableView *table;
@property UILabel *note;
@property NSString *listID,*appName;
@property NSInteger slot;
@property NSArray *items,*matches;
@property(copy) void (^action)(NSString *,NSNumber *);
@end
@implementation DeckPicker
-(UIButton*)button:(NSString*)title frame:(CGRect)rect tint:(UIColor*)ink selector:(SEL)sel{
 UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];b.frame=rect;
 b.titleLabel.font=[UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
 [b setTitle:title forState:UIControlStateNormal];[b setTitleColor:ink forState:UIControlStateNormal];
 [b setTitleColor:[ink colorWithAlphaComponent:.55] forState:UIControlStateHighlighted];
 [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
 [_panel addSubview:b];return b;
}
-(UILabel*)label:(NSString*)title frame:(CGRect)rect size:(CGFloat)size{
 UILabel *label=[[UILabel alloc]initWithFrame:rect];label.text=title;label.textColor=tone(Ink);
 label.font=[UIFont systemFontOfSize:size weight:UIFontWeightSemibold];
 label.adjustsFontSizeToFitWidth=YES;label.minimumScaleFactor=.8;
 [_panel addSubview:label];return label;
}
-(instancetype)initWithSlot:(NSInteger)slot name:(NSString*)name anchor:(CGRect)anchor{
 if((self=[super initWithFrame:CGRectMake(0,0,1024,768)])){
  _slot=slot;_appName=name;self.accessibilityViewIsModal=YES;
  UIControl *shade=[[UIControl alloc]initWithFrame:self.bounds];
  shade.backgroundColor=[UIColor colorWithWhite:0 alpha:name?.33:.52];
  [shade addTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];[self addSubview:shade];
  _panel=[UIView new];_panel.layer.cornerRadius=21;_panel.layer.borderWidth=1;_panel.layer.borderColor=tone(Edge).CGColor;
  _panel.layer.shadowColor=UIColor.blackColor.CGColor;_panel.layer.shadowRadius=24;
  _panel.layer.shadowOpacity=.22;_panel.layer.shadowOffset=CGSizeMake(0,8);
  _panel.backgroundColor=tone(Surface);[self addSubview:_panel];
  if(name){
   CGFloat x=MAX(16,MIN(744,CGRectGetMidX(anchor)-132));
   _panel.frame=CGRectMake(x,CGRectGetMinY(anchor)-126,264,116);
   UILabel *title=[self label:name frame:CGRectMake(16,12,232,30) size:18];title.textAlignment=NSTextAlignmentCenter;
   UIButton *change=[self button:@"替换" frame:CGRectMake(12,54,116,49) tint:tone(Cyan) selector:@selector(choose)];
   UIColor *red=lightMode?[UIColor colorWithRed:.78 green:.13 blue:.19 alpha:1]:[UIColor colorWithRed:1 green:.46 blue:.5 alpha:1];
   UIButton *del=[self button:@"删除" frame:CGRectMake(136,54,116,49) tint:red selector:@selector(removeSlot)];
   del.accessibilityHint=@"仅删除快捷方式，保留 Mac 应用";
   change.backgroundColor=[tone(Cyan) colorWithAlphaComponent:.12];del.backgroundColor=[red colorWithAlphaComponent:.12];
   change.layer.cornerRadius=del.layer.cornerRadius=12;
  }
 }
 return self;
}
-(void)cancel{_action(@"cancel",nil);}
-(void)removeSlot{_action(@"remove",@YES);}
-(void)choose{
 for(UIView *v in _panel.subviews)[v removeFromSuperview];
 _panel.frame=CGRectMake(212,66,600,636);self.subviews.firstObject.backgroundColor=[UIColor colorWithWhite:0 alpha:.52];
 [self label:_appName?[@"替换  " stringByAppendingString:_appName]:@"添加应用" frame:CGRectMake(24,16,460,38) size:23];
 [self button:@"取消" frame:CGRectMake(512,12,76,46) tint:tone(Cyan) selector:@selector(cancel)];
 _filter=[[UITextField alloc]initWithFrame:CGRectMake(20,68,560,48)];_filter.backgroundColor=tone(Canvas);
 _filter.leftView=[[UIView alloc]initWithFrame:CGRectMake(0,0,16,1)];_filter.leftViewMode=UITextFieldViewModeAlways;
 _filter.attributedPlaceholder=[[NSAttributedString alloc]initWithString:@"搜索 Mac 上的应用" attributes:@{NSForegroundColorAttributeName:tone(Muted)}];
 _filter.textColor=tone(Ink);_filter.tintColor=tone(Cyan);_filter.layer.cornerRadius=12;
 _filter.font=[UIFont systemFontOfSize:17];_filter.autocorrectionType=UITextAutocorrectionTypeNo;
 _filter.autocapitalizationType=UITextAutocapitalizationTypeNone;_filter.clearButtonMode=UITextFieldViewModeWhileEditing;
 _filter.keyboardAppearance=lightMode?UIKeyboardAppearanceLight:UIKeyboardAppearanceDark;
 _filter.returnKeyType=UIReturnKeySearch;_filter.delegate=self;
 [_filter addTarget:self action:@selector(refresh) forControlEvents:UIControlEventEditingChanged];[_panel addSubview:_filter];
 _table=[[UITableView alloc]initWithFrame:CGRectMake(16,128,568,490) style:UITableViewStylePlain];
 _table.tableFooterView=[UIView new];_table.rowHeight=62;_table.backgroundColor=UIColor.clearColor;
 _table.separatorColor=tone(Edge);_table.separatorInset=UIEdgeInsetsMake(0,66,0,10);
 _table.delegate=self;_table.dataSource=self;_table.keyboardDismissMode=UIScrollViewKeyboardDismissModeOnDrag;
 [_panel addSubview:_table];
 _note=[self label:@"正在读取 Mac 应用列表…" frame:_table.frame size:17];_note.textAlignment=NSTextAlignmentCenter;_note.textColor=tone(Muted);
 _listID=NSUUID.UUID.UUIDString;_action(@"list",nil);
 __weak DeckPicker *weak=self;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC),dispatch_get_main_queue(),^{
  if(!weak.items)weak.note.text=@"暂未收到应用列表，请取消后重试";
 });
}
-(void)avoidKeyboard:(CGRect)blocked{
 if(!_table)return;
 CGRect area=self.bounds;
 if(blocked.size.width>768)area.size.height=MIN(768,CGRectGetMinY(blocked));
 else if(blocked.size.height>560){
  if(CGRectGetMidX(blocked)>512)area.size.width=CGRectGetMinX(blocked);
  else {area.origin.x=CGRectGetMaxX(blocked);area.size.width=1024-area.origin.x;}
 }
 CGFloat height=MAX(206,MIN(636,area.size.height-24));
 _panel.frame=CGRectMake(MAX(8,MIN(416,CGRectGetMidX(area)-300)),MAX(8,CGRectGetMidY(area)-height/2),600,height);
 _table.frame=CGRectMake(16,128,568,height-146);_note.frame=_table.frame;
}
-(BOOL)textFieldShouldReturn:(UITextField*)textField{[textField resignFirstResponder];return YES;}
-(void)refresh{
 if(!_items)return;
 NSString *query=[_filter.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
 _matches=!query.length?_items:[_items filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *item,NSDictionary *bindings){
  return [item[@"name"] localizedCaseInsensitiveContainsString:query]||[item[@"alias"] localizedCaseInsensitiveContainsString:query];
 }]];
 _note.text=_items.count?@"没有匹配的应用":@"没有其他可添加的应用";_note.hidden=_matches.count>0;
 [_table reloadData];_table.contentOffset=CGPointZero;
}
-(void)receive:(NSDictionary*)packet{
 if(![_listID isEqual:packet[@"appList"]]||![packet[@"choices"] isKindOfClass:NSArray.class])return;
 NSMutableArray *valid=[NSMutableArray array];
 for(NSDictionary *item in packet[@"choices"]){
  if([item isKindOfClass:NSDictionary.class]&&[item[@"name"] isKindOfClass:NSString.class]&&
     [item[@"alias"] isKindOfClass:NSString.class]&&[item[@"icon"] isKindOfClass:NSString.class]&&
     [item[@"id"] isKindOfClass:NSNumber.class])[valid addObject:item];
 }
 _items=valid;[self refresh];
}
-(NSInteger)tableView:(UITableView*)table numberOfRowsInSection:(NSInteger)section{return _matches.count;}
-(UITableViewCell*)tableView:(UITableView*)table cellForRowAtIndexPath:(NSIndexPath*)index{
 UITableViewCell *cell=[table dequeueReusableCellWithIdentifier:@"app"];
 if(!cell){
  cell=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"app"];
  cell.backgroundColor=UIColor.clearColor;cell.selectedBackgroundView=[UIView new];cell.selectedBackgroundView.backgroundColor=tone(Control);
  UIImageView *icon=[[UIImageView alloc]initWithFrame:CGRectMake(8,9,44,44)];icon.tag=11;[cell.contentView addSubview:icon];
  UILabel *name=[[UILabel alloc]initWithFrame:CGRectMake(66,0,448,62)];name.tag=12;
  name.font=[UIFont systemFontOfSize:17 weight:UIFontWeightMedium];name.textColor=tone(Ink);[cell.contentView addSubview:name];
  UILabel *plus=[[UILabel alloc]initWithFrame:CGRectMake(522,0,42,62)];plus.textColor=tone(Cyan);
  plus.text=_appName?@"⇄":@"+";plus.font=[UIFont systemFontOfSize:24];plus.textAlignment=NSTextAlignmentCenter;[cell.contentView addSubview:plus];
 }
 NSDictionary *item=_matches[index.row];
 ((UILabel*)[cell.contentView viewWithTag:12]).text=item[@"name"];
 ((UIImageView*)[cell.contentView viewWithTag:11]).image=[UIImage imageWithData:[[NSData alloc]initWithBase64EncodedString:item[@"icon"] options:0]];
 return cell;
}
-(void)tableView:(UITableView*)table didSelectRowAtIndexPath:(NSIndexPath*)index{
 if(index.row<_matches.count)_action(@"choice",_matches[index.row][@"id"]);
}
@end
