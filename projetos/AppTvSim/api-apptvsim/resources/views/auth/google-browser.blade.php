<!doctype html>
<html lang="pt-BR">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <meta name="color-scheme" content="dark">
    <title>{{ $confirmed ? 'Google confirmado' : 'Continuar login' }} — TV Sim Brasil</title>
    <style>
        @font-face{font-family:Inter;src:url('/fonts/Inter-VariableFont.ttf') format('truetype');font-weight:100 900;font-display:swap}
        *{box-sizing:border-box}html{min-height:100%;background:#020e0b}body{margin:0;color:#f4faf7;font-family:Inter,system-ui,sans-serif;-webkit-font-smoothing:antialiased;background:radial-gradient(ellipse at 0% 50%,#063b2a70,transparent 52%),radial-gradient(ellipse at 95% 0%,#07413660,transparent 45%),#020e0b;min-height:100svh;isolation:isolate}
        .scene{position:fixed;inset:0;overflow:hidden;pointer-events:none;z-index:-1}.posters{position:absolute;right:-70px;top:-85px;display:flex;gap:18px;transform:perspective(850px) rotateY(-27deg) rotateZ(-13deg);opacity:.5;mask-image:linear-gradient(to bottom,#000,transparent 96%)}.posters img{width:190px;height:280px;object-fit:cover;border-radius:12px;border:1px solid #62e6b42b}.posters img:nth-child(2){margin-top:70px}.posters img:nth-child(3){margin-top:140px}
        .planet{position:absolute;width:1120px;height:800px;right:-580px;bottom:-620px;border:1px solid #19dfa4;border-radius:50%;transform:rotate(-32deg);background:radial-gradient(ellipse at 25% 0%,#0b5a48 0,#04251e 16%,#020e0b 48%);box-shadow:0 -4px 24px #00e8a43d,0 -1px 4px #62ffd5}
        .shell{width:min(1120px,100%);margin:auto;padding:40px 48px 24px}.brand{display:inline-flex;align-items:center;gap:14px}.brand img{width:180px;height:auto}.brand span{border-left:1px solid #9ac2af55;padding-left:14px;font-size:13px;letter-spacing:.14em;color:#bbd2c7}
        main{width:min(510px,100%);margin:64px 0 48px 36px;text-align:center}.eyebrow{text-transform:uppercase;color:#90b3a3;letter-spacing:.2em;font-size:10px;font-weight:600;margin:0 0 22px}.status-icon{width:86px;height:86px;margin:auto auto 26px;border:2px solid #08d995;border-radius:50%;display:grid;place-items:center;color:#08df9b;box-shadow:0 0 48px #00db9420}.status-icon svg{width:43px;height:43px;fill:none;stroke:currentColor;stroke-width:2.8;stroke-linecap:round;stroke-linejoin:round}h1{font-size:clamp(29px,3.4vw,42px);letter-spacing:-.045em;line-height:1.12;margin:0 0 18px;font-weight:700}.lead{font-size:16px;line-height:1.7;color:#b5c8bf;margin:0 auto 30px;max-width:440px}
        .account{padding:22px;text-align:left;border:1px solid #8dd6b52b;border-radius:20px;background:linear-gradient(125deg,#193c2e66,#071c155c);box-shadow:0 16px 60px #00000021}.provider{display:flex;align-items:center;gap:14px}.google{background:#fff;border-radius:12px;padding:12px;width:50px;height:50px;object-fit:contain}.provider strong{font-size:16px;font-weight:600;display:block}.provider small{display:block;color:#a5bdb1;font-size:13px;margin-top:5px}.badge{margin-left:auto;width:26px;height:26px;background:#08d995;color:#002b1c;border-radius:50%;display:grid;place-items:center}.badge svg{width:17px;height:17px;fill:none;stroke:currentColor;stroke-width:2.8;stroke-linecap:round;stroke-linejoin:round}.next-step{border-top:1px solid #a9d9bf24;margin:20px 0 0;padding-top:18px;display:flex;gap:12px;align-items:flex-start;color:#c7d6ce;font-size:13px;line-height:1.6}.next-step svg{width:21px;height:21px;flex-shrink:0;fill:none;stroke:#6bceaa;stroke-width:1.7;stroke-linecap:round;stroke-linejoin:round}
        .return{display:flex;align-items:center;justify-content:center;gap:12px;min-height:60px;padding:16px 20px;background:#0bdc97;color:#002417;border-radius:15px;text-decoration:none;font-size:17px;font-weight:700;margin-top:28px;box-shadow:0 10px 36px #00d58a15;transition:background .15s,transform .15s}.return:hover{background:#37edb1;transform:translateY(-1px)}.return:focus-visible{outline:3px solid #fff;outline-offset:5px}.return svg{height:23px;width:23px;fill:none;stroke:currentColor;stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round}.manual{font-size:12px;line-height:1.8;color:#8fa99b;max-width:360px;margin:22px auto 0}.manual strong{color:#bed4c8;font-weight:500}footer{font-size:10px;letter-spacing:.05em;color:#6f8b7c;text-align:center;width:min(510px,100%);margin-left:36px;padding-bottom:16px}.failed .status-icon{border-color:#e7bd76;color:#e7bd76;box-shadow:none}
        @media(min-width:1200px){.posters{right:0;top:30px}.posters img{width:215px;height:310px}.planet{right:-400px;bottom:-560px}}
        @media(max-width:700px){.shell{padding:28px 24px 20px}.brand img{width:145px}.brand span{font-size:10px;padding-left:10px}.brand{gap:10px}main{margin:58px auto 36px}.posters{right:-120px;top:-50px;opacity:.18;gap:10px}.posters img{width:125px;height:180px}.posters img:nth-child(2){margin-top:40px}.posters img:nth-child(3){margin-top:80px}.planet{width:900px;height:600px;right:-610px;bottom:-490px}.eyebrow{font-size:9px;margin-bottom:20px}.status-icon{width:76px;height:76px;margin-bottom:24px}h1{font-size:32px}.lead{font-size:14px;margin-bottom:26px}.account{padding:19px}.provider strong{font-size:15px}.return{font-size:16px;min-height:58px}.manual{font-size:11px}footer{margin-left:0;width:100%}}
        @media(prefers-reduced-motion:reduce){.return{transition:none}}
    </style>
</head>
<body class="{{ $failed ? 'failed' : '' }}">
    <div class="scene" aria-hidden="true">
        <div class="posters"><img src="/images/auth/programa-brasil.png" alt=""><img src="/images/auth/programa-jerusa.png" alt=""><img src="/images/auth/programa-destaque.png" alt=""></div>
        <div class="planet"></div>
    </div>
    <div class="shell">
        <header class="brand"><img src="/images/auth/tvsim-logo.png" alt="TV Sim"><span>BRASIL</span></header>
        <main>
            <p class="eyebrow">Sua próxima conexão é com o TV Sim</p>
            <div class="status-icon" aria-hidden="true">
                <svg viewBox="0 0 32 32">
                    @if($confirmed)<path d="m8 16 5.5 5.5L25 10"/>
                    @elseif($failed)<path d="M16 8v10m0 5v.1"/>
                    @else<path d="M7 16h18m-7-7 7 7-7 7"/>@endif
                </svg>
            </div>
            <h1>{{ $confirmed ? 'Google confirmado!' : ($failed ? 'Vamos tentar de novo?' : 'Continue no aplicativo') }}</h1>
            <p class="lead">{{ $message }}</p>
            <section class="account" aria-label="Próximo passo do login">
                <div class="provider">
                    <img class="google" src="/images/auth/google.png" alt="" width="50" height="50">
                    <div><strong>{{ $confirmed ? 'Identidade confirmada' : 'Entrar com Google' }}</strong><small>{{ $confirmed ? 'Google' : 'Continue pelo TV Sim Brasil' }}</small></div>
                    @if($confirmed)<span class="badge" aria-label="Confirmada"><svg viewBox="0 0 24 24"><path d="m5 12 4 4L19 6"/></svg></span>@endif
                </div>
                <p class="next-step"><svg viewBox="0 0 24 24" aria-hidden="true"><rect x="6" y="2" width="12" height="20" rx="3"/><path d="M10 18h4"/></svg><span>{{ $confirmed ? 'Agora volte ao aplicativo para concluir o login e continuar de onde parou.' : 'Volte ao aplicativo para conferir sua tentativa de login ou começar novamente.' }}</span></p>
            </section>
            <a class="return" href="{{ $returnUri }}"><svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="6" width="18" height="15" rx="3"/><path d="m8 2 4 4 4-4m-6 9 5 3-5 3z"/></svg>Voltar ao aplicativo</a>
            <p class="manual">Se o aplicativo não abrir, <strong>você pode fechar esta página agora</strong> e voltar ao TV Sim manualmente.</p>
        </main>
        <footer>TV Sim Brasil · Sua programação, do seu jeito.</footer>
    </div>
</body>
</html>
