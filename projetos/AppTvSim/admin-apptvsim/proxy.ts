import { NextRequest, NextResponse } from 'next/server'

export function proxy(request: NextRequest) {
  const token = request.cookies.get('admin_access_token')
  const isLoginPage = request.nextUrl.pathname.startsWith('/login')

  // Só confere se o cookie existe, não se é válido — quem valida de verdade
  // é o (dashboard)/layout.tsx via /admin/auth/me. Por isso não há bounce
  // automático /login→/ aqui quando o cookie existe: um cookie presente mas
  // expirado/inválido criaria loop infinito (/ → layout invalida → /login →
  // proxy vê cookie "existe" → / → ...) sem nunca chegar no formulário.
  if (!token && !isLoginPage) {
    return NextResponse.redirect(new URL('/login', request.url))
  }

  return NextResponse.next()
}

export const config = {
  // Exclui _next/static, _next/image, favicon e os próprios Route Handlers
  // (proteger /api/ causaria loop infinito no fluxo de refresh)
  matcher: ['/((?!_next/static|_next/image|favicon.ico|api/).*)'],
}
