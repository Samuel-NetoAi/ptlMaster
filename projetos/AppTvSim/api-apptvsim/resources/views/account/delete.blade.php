<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Excluir conta — TV Sim Brasil</title>
    {{-- Página de conta: não deve ser indexada nem aparecer em busca. --}}
    <meta name="robots" content="noindex, nofollow">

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
        .card { max-width: 460px; width: 100%; }
        h1 { font-size: 22px; margin: 0 0 12px; }
        p { color: rgba(255, 255, 255, 0.7); font-size: 14px; line-height: 1.6; margin: 0 0 16px; }
        label { display: block; font-size: 13px; font-weight: 600; margin: 0 0 8px; }
        .field { margin: 0 0 16px; }
        input[type="email"], input[type="password"] {
            width: 100%;
            box-sizing: border-box;
            background: #111316;
            border: 1px solid rgba(255, 255, 255, 0.16);
            border-radius: 12px;
            color: #fff;
            font-size: 14px;
            padding: 12px;
        }
        input:focus { outline: 2px solid #17C984; outline-offset: 1px; }
        .btn {
            display: inline-block;
            background: #17C984;
            color: #0B0F0D;
            border: 0;
            text-decoration: none;
            font-weight: 700;
            padding: 13px 28px;
            border-radius: 999px;
            font-size: 14px;
            cursor: pointer;
            font-family: inherit;
        }
        .btn-danger { background: #E5484D; color: #fff; }
        .actions { display: flex; gap: 12px; align-items: center; flex-wrap: wrap; margin-top: 24px; }
        .alert {
            background: rgba(229, 72, 77, 0.12);
            border: 1px solid rgba(229, 72, 77, 0.4);
            border-radius: 12px;
            padding: 12px 14px;
            font-size: 13px;
            line-height: 1.5;
            margin: 0 0 20px;
        }
        ul { color: rgba(255, 255, 255, 0.7); font-size: 14px; line-height: 1.7; padding-left: 20px; margin: 0 0 16px; }
        .check { display: flex; gap: 10px; align-items: flex-start; font-size: 13px; color: rgba(255,255,255,0.8); }
        .check input { margin-top: 2px; flex-shrink: 0; }
        .brand { margin-top: 36px; font-size: 12px; color: rgba(255, 255, 255, 0.4); }
        .ok { color: #17C984; }
    </style>
</head>
<body>
<div class="card">

    @if($step === 'form')
        <h1>Excluir sua conta</h1>

        @if(!empty($error))
            <div class="alert">{{ $error }}</div>
        @endif

        <p>
            Informe o e-mail e a senha da sua conta no TV Sim Streaming. Ao
            confirmar, a exclusão acontece imediatamente e:
        </p>
        <ul>
            <li>seu nome, e-mail e foto de perfil serão apagados;</li>
            <li>você será desconectado de todos os dispositivos;</li>
            <li>seu histórico e sua lista deixam de ser acessíveis;</li>
            <li>a ação <strong>não pode ser desfeita</strong>.</li>
        </ul>

        <form method="POST" action="{{ route('account.delete.destroy') }}">
            @csrf
            <div class="field">
                <label for="email">E-mail</label>
                <input type="email" id="email" name="email" required autocomplete="email"
                       value="{{ old('email') }}" placeholder="voce@exemplo.com">
            </div>
            <div class="field">
                <label for="password">Senha</label>
                <input type="password" id="password" name="password" required autocomplete="current-password">
            </div>
            <label class="check">
                <input type="checkbox" name="confirmacao" value="1" required>
                <span>Entendi que a exclusão é definitiva e quero remover esta conta.</span>
            </label>
            <div class="actions">
                <button type="submit" class="btn btn-danger">Excluir minha conta</button>
            </div>
        </form>

    @else
        <h1 class="ok">Conta excluída</h1>
        <p>
            Sua conta foi removida e todas as sessões foram encerradas. Os dados
            pessoais associados a ela foram apagados dos nossos sistemas.
        </p>
        <p>
            Se quiser voltar a usar o TV Sim Streaming, basta criar uma conta nova
            com o mesmo e-mail.
        </p>
    @endif

    <div class="brand">TV Sim Brasil</div>
</div>
</body>
</html>
