<?php

namespace App\Http\Controllers\Api\Auth;

use App\Http\Controllers\Controller;
use App\Services\Auth\BrowserAuthException;
use App\Services\Auth\GoogleBrowserAuthService;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class GoogleBrowserController extends Controller
{
    public function __construct(private readonly GoogleBrowserAuthService $flow) {}

    public function start(Request $request)
    {
        $data = $request->validate([
            'code_challenge' => ['required', 'regex:/^[A-Za-z0-9_-]{43}$/'],
            'device_name' => ['required', 'string', 'max:100'],
        ]);

        return $this->execute(fn () => response()->json(['data' => $this->flow->start($data['code_challenge'], $data['device_name'])], 201));
    }

    public function complete(Request $request)
    {
        $data = $this->proof($request);
        $request->validate(['link_code' => ['nullable', 'regex:/^[0-9]{6}$/']]);
        // Optional authenticated linking; only an access session can approve it.
        $user = Auth::guard('sanctum')->user();
        if ($user && ! str_starts_with($user->currentAccessToken()?->name ?? '', 'access:')) {
            $user = null;
        }

        return $this->execute(fn () => $this->flow->complete($data['transaction_id'], $data['code_verifier'], $request->input('link_code'), $user));
    }

    public function cancel(Request $request)
    {
        $data = $this->proof($request);

        return $this->execute(function () use ($data) {
            $this->flow->cancel($data['transaction_id'], $data['code_verifier']);

            return response()->json(['data' => ['status' => 'cancelled']]);
        });
    }

    public function linkCode(Request $request)
    {
        $data = $this->proof($request);

        return $this->execute(function () use ($data) {
            $this->flow->sendLinkCode($data['transaction_id'], $data['code_verifier']);

            return response()->json(['data' => ['status' => 'sent']]);
        });
    }

    private function proof(Request $request): array
    {
        return $request->validate([
            'transaction_id' => ['required', 'uuid'],
            'code_verifier' => ['required', 'regex:/^[A-Za-z0-9._~\-]{43,128}$/'],
        ]);
    }

    private function execute(callable $action)
    {
        try {
            if (! $this->flow->available()) {
                throw new BrowserAuthException('GOOGLE_BROWSER_UNAVAILABLE', 'Login Google temporariamente indisponível. Use e-mail e senha.', 503);
            }

            return $action()->withHeaders(['Cache-Control' => 'no-store', 'Pragma' => 'no-cache']);
        } catch (BrowserAuthException $e) {
            return response()->json(['error' => ['code' => $e->errorCode, 'message' => $e->getMessage(), 'details' => null]], $e->status)
                ->header('Cache-Control', 'no-store');
        } catch (UniqueConstraintViolationException) {
            return response()->json(['error' => ['code' => 'GOOGLE_ACCOUNT_CONFLICT', 'message' => 'A conta mudou durante o login. Tente novamente.', 'details' => null]], 409)
                ->header('Cache-Control', 'no-store');
        }
    }
}
