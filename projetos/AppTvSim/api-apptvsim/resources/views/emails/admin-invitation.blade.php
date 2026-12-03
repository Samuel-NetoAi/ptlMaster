<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="UTF-8">
    <title>Convite — Painel Admin TV SIM</title>
    <style>
        body { font-family: Arial, sans-serif; background: #f4f4f4; margin: 0; padding: 20px; }
        .card { background: #fff; border-radius: 8px; padding: 32px; max-width: 480px; margin: 0 auto; }
        h1 { color: #1a1a2e; font-size: 20px; }
        p { color: #444; line-height: 1.6; }
        .btn { display: inline-block; background: #e50914; color: #fff; text-decoration: none;
               padding: 12px 28px; border-radius: 6px; font-weight: bold; margin: 16px 0; }
        .note { font-size: 12px; color: #999; margin-top: 24px; }
    </style>
</head>
<body>
<div class="card">
    <h1>Você foi convidado para o painel admin da TV SIM Brasil</h1>
    <p>
        <strong>{{ $invitedBy }}</strong> convidou você (<strong>{{ $email }}</strong>)
        para acessar o painel administrativo com o papel de <strong>{{ $roleLabel }}</strong>.
    </p>
    <p>Clique no botão abaixo para aceitar o convite e criar sua senha:</p>
    <a href="{{ $acceptUrl }}" class="btn">Aceitar convite</a>
    <p class="note">
        Este link expira em <strong>{{ $expiresAt }}</strong>.<br>
        Se você não esperava este convite, ignore este e-mail.
    </p>
</div>
</body>
</html>
