<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>{{ $title }} — {{ $canalName }}</title>

    {{-- Só metadado (título/sinopse/thumbnail) — nunca video_ref/URL de
         stream aqui, essa página não tem auth. --}}
    <meta property="og:type" content="video.other">
    <meta property="og:title" content="{{ $title }}">
    <meta property="og:description" content="{{ \Illuminate\Support\Str::limit($description, 160) }}">
    <meta property="og:url" content="{{ $canonicalUrl }}">
    @if($thumbnailUrl)
        <meta property="og:image" content="{{ $thumbnailUrl }}">
    @endif
    <meta name="twitter:card" content="summary_large_image">

    <style>
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Arial, sans-serif;
            background: #050706;
            color: #fff;
            margin: 0;
            padding: 24px;
            display: flex;
            align-items: center;
            justify-content: center;
            min-height: 100vh;
            box-sizing: border-box;
        }
        .card {
            max-width: 420px;
            width: 100%;
            text-align: center;
        }
        .thumb {
            width: 100%;
            max-width: 260px;
            aspect-ratio: 9 / 16;
            object-fit: cover;
            border-radius: 16px;
            margin: 0 auto 24px;
            display: block;
            background: #111316;
        }
        h1 { font-size: 18px; margin: 0 0 8px; }
        p { color: rgba(255, 255, 255, 0.7); font-size: 14px; line-height: 1.5; margin: 0 0 24px; }
        .btn {
            display: inline-block;
            background: {{ $canalColor }};
            color: {{ $canalForeground }};
            text-decoration: none;
            font-weight: 700;
            padding: 12px 28px;
            border-radius: 999px;
            font-size: 14px;
        }
        .brand { margin-top: 32px; font-size: 12px; color: rgba(255, 255, 255, 0.4); }
    </style>
</head>
<body>
<div class="card">
    @if($thumbnailUrl)
        <img class="thumb" src="{{ $thumbnailUrl }}" alt="">
    @endif
    <h1>{{ $title }}</h1>
    @if($description)
        <p>{{ \Illuminate\Support\Str::limit($description, 140) }}</p>
    @endif
    <a class="btn" href="{{ $canonicalUrl }}">Abrir no app {{ $canalName }}</a>
    <div class="brand">{{ $canalName }}</div>
</div>
</body>
</html>
