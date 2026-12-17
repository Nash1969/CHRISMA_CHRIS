import 'dart:js_interop';

@JS('shareChrismaInvite')
external JSPromise<JSAny?> _share(JSString message);

Future<void> shareWeb(String text) async {
  await _share(text.toJS).toDart;
}
