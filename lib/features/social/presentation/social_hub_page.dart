import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/providers/core_providers.dart';
import '../../core/security/access_policy.dart';

class SocialHubPage extends ConsumerStatefulWidget {
 const SocialHubPage({super.key});
 @override ConsumerState<SocialHubPage> createState()=>_SocialHubPageState();
}
class _SocialHubPageState extends ConsumerState<SocialHubPage> {
 Future<List<Map<String,dynamic>>>? _future;
 @override void initState(){super.initState();_future=_load();}
 Future<List<Map<String,dynamic>>> _load() async {
  final db=ref.read(supabaseClientProvider); if(db==null)throw StateError('Supabase غير متصل');
  final rows=await db.from('social_accounts').select().eq('is_active',true).order('platform');
  return rows.map((e)=>Map<String,dynamic>.from(e)).toList();
 }
 Future<void> _add() async {
  final db=ref.read(supabaseClientProvider); if(db==null)return;
  final data=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>const _SocialAccountDialog());
  if(data==null)return;
  try{await db.from('social_accounts').insert({...data,'created_by_uid':db.auth.currentUser!.id});if(mounted)setState(()=>_future=_load());}
  catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر الحفظ: $e')));}
 }
 Future<void> _open(String value) async {final uri=Uri.tryParse(value);if(uri==null||!{'https','http'}.contains(uri.scheme))return;await launchUrl(uri,mode:LaunchMode.externalApplication);}
 @override Widget build(BuildContext context){
  final policy=ref.watch(accessPolicyProvider).valueOrNull;
  final canManage=policy?.allows(CodexPermission.manageSocial)==true;
  return Directionality(textDirection:TextDirection.rtl,child:Scaffold(
   appBar:AppBar(title:const Text('Social Hub – إدارة السوشيال'),actions:[IconButton(onPressed:()=>setState(()=>_future=_load()),icon:const Icon(Icons.refresh))]),
   floatingActionButton:canManage?FloatingActionButton.extended(onPressed:_add,icon:const Icon(Icons.add),label:const Text('إضافة حساب')):null,
   body:FutureBuilder<List<Map<String,dynamic>>>(future:_future,builder:(context,snapshot){
    if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(snapshot.hasError)return Center(child:Text('تعذر تحميل الحسابات: \${snapshot.error}'));
    final rows=snapshot.data??[];
    if(rows.isEmpty)return const Center(child:Text('لا توجد حسابات مضافة. أضف حسابات CODEX لبدء إدارتها.'));
    return ListView(padding:const EdgeInsets.all(16),children:[
     Card(child:Padding(padding:const EdgeInsets.all(16),child:Text('حسابات CODEX النشطة: \${rows.length}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:18)))),
     for(final item in rows) Card(child:ListTile(
      leading:Icon(switch(item['platform']){'facebook'=>Icons.facebook,'instagram'=>Icons.camera_alt_outlined,'tiktok'=>Icons.music_note,'youtube'=>Icons.play_circle_outline,_=>Icons.public}),
      title:Text(item['display_name'] as String),subtitle:Text('\${item['platform']} • \${item['handle']??''}\n\${item['contact_email']??''}'),
      isThreeLine:true,trailing:IconButton(icon:const Icon(Icons.open_in_new),onPressed:()=>_open(item['profile_url'] as String)),
     ))
    ]);
   })
  ));
 }
}
class _SocialAccountDialog extends StatefulWidget{const _SocialAccountDialog();@override State<_SocialAccountDialog> createState()=>_SocialAccountDialogState();}
class _SocialAccountDialogState extends State<_SocialAccountDialog>{
 final name=TextEditingController(),handle=TextEditingController(),url=TextEditingController(),email=TextEditingController(),phone=TextEditingController();
 String platform='facebook';
 @override void dispose(){for(final c in [name,handle,url,email,phone]){c.dispose();}super.dispose();}
 @override Widget build(BuildContext context)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('إضافة حساب سوشيال'),content:SizedBox(width:420,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
 DropdownButtonFormField<String>(value:platform,decoration:const InputDecoration(labelText:'المنصة'),items:const [DropdownMenuItem(value:'facebook',child:Text('Facebook')),DropdownMenuItem(value:'instagram',child:Text('Instagram')),DropdownMenuItem(value:'tiktok',child:Text('TikTok')),DropdownMenuItem(value:'linkedin',child:Text('LinkedIn')),DropdownMenuItem(value:'youtube',child:Text('YouTube')),DropdownMenuItem(value:'other',child:Text('أخرى'))],onChanged:(v)=>setState(()=>platform=v??'facebook')),
 for(final entry in [(name,'اسم الصفحة / الحساب'),(handle,'اسم المستخدم'),(url,'رابط الصفحة'),(email,'البريد الإلكتروني (اختياري)'),(phone,'رقم الهاتف (اختياري)')])Padding(padding:const EdgeInsets.only(top:8),child:TextField(controller:entry.$1,decoration:InputDecoration(labelText:entry.$2,border:const OutlineInputBorder()))),
 const Text('لا تحفظ كلمة المرور داخل النظام. استخدم OAuth الرسمي للربط الآمن.',style:TextStyle(color:Colors.deepOrange,fontSize:11))
 ]))),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),FilledButton(onPressed:(){final u=Uri.tryParse(url.text.trim());if(name.text.trim().isEmpty||u==null||!{'https','http'}.contains(u.scheme))return;Navigator.pop(context,{'platform':platform,'display_name':name.text.trim(),'handle':handle.text.trim(),'profile_url':url.text.trim(),'contact_email':email.text.trim().isEmpty?null:email.text.trim(),'contact_phone':phone.text.trim().isEmpty?null:phone.text.trim(),'created_by_uid':''});},child:const Text('حفظ'))]);
}
