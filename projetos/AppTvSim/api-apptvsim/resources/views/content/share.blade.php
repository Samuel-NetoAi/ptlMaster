<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>{{ $title }} — {{ $canalName }}</title>
    <meta property="og:type" content="video.other">
    <meta property="og:title" content="{{ $title }}">
    <meta property="og:description" content="{{ \Illuminate\Support\Str::limit($description, 160) }}">
    <meta property="og:url" content="{{ $canonicalUrl }}">
    @if($thumbnailUrl)<meta property="og:image" content="{{ $thumbnailUrl }}">@endif
    <meta name="twitter:card" content="summary_large_image">
    <style>
        body { margin:0; padding:32px 20px; background:#050706; color:#fff; font-family:system-ui,sans-serif; text-align:center; }
        main { max-width:540px; margin:40px auto; }
        img { width:100%; max-height:420px; object-fit:contain; border-radius:16px; }
        h1 { font-size:26px; } p { color:#c5ccc8; line-height:1.6; }
        a { display:inline-block; margin:8px; padding:14px 24px; border-radius:24px; background:#18c98b; color:#001c12; text-decoration:none; font-weight:700; }
    </style>
</head>
<body><main>
    @if($thumbnailUrl)<img src="{{ $thumbnailUrl }}" alt="Capa de {{ $title }}">@endif
    <p>{{ $canalName }}</p><h1>{{ $title }}</h1>
    @if($description)<p>{{ \Illuminate\Support\Str::limit($description, 320) }}</p>@endif
    <p>Assista no aplicativo TV Sim. Se necessário, entre na sua conta para continuar.</p>
    <a href="{{ $canonicalUrl }}">Abrir no app</a>
    <a href="https://play.google.com/store/apps/details?id=com.tvsimbrasil.simplay">Baixar para Android</a>
</main></body>
</html>
