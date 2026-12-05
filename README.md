# Tida

Organizador local de imagens para Android e iOS. No painel inicial, abra **Analisar biblioteca** para autorizar acesso. A limpeza passa por revisão e confirmação.

## Executar

```sh
flutter pub get
flutter run
flutter run --dart-define=TIDA_DEMO=true
flutter analyze
flutter test
flutter build apk --release
```

Para iOS use macOS com Xcode e uma equipe de assinatura configurada e execute `flutter build ipa`. Antes de distribuir o Android, configure seu identificador e sua chave de assinatura de publicação.
