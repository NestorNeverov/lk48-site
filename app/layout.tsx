import type { Metadata, Viewport } from "next";
import { headers } from "next/headers";
import { STATIC_FEED } from "./lib/telegram";
import "./globals.css";

async function siteOrigin() {
  // Статичная копия для хостинга собирается заранее — адрес сайта берём из ленты, заголовков запроса там нет.
  if (STATIC_FEED?.static?.origin) return STATIC_FEED.static.origin;
  const requestHeaders = await headers();
  const host = requestHeaders.get("x-forwarded-host") ?? requestHeaders.get("host") ?? "localhost:3000";
  const protocol = requestHeaders.get("x-forwarded-proto") ?? (host.includes("localhost") ? "http" : "https");
  return `${protocol}://${host}`;
}

export async function generateMetadata(): Promise<Metadata> {
  const origin = await siteOrigin();

  return {
    title: "Липецкий котёл — новости и аналитика Липецка и области",
    description:
      "Новости, аналитика и расследования о Липецке и Липецкой области: бюджет, власть, суды, ЖКХ, экономика. Лента Telegram-канала @lippot обновляется на сайте автоматически.",
    // Фавикон «Л»: мелкие размеры выровнены по пиксельной сетке, поэтому во вкладке берутся PNG, а не SVG.
    icons: {
      icon: [
        { url: "/favicon.ico", sizes: "16x16 32x32 48x48" },
        { url: "/favicon-16.png", sizes: "16x16", type: "image/png" },
        { url: "/favicon-32.png", sizes: "32x32", type: "image/png" },
        { url: "/favicon-48.png", sizes: "48x48", type: "image/png" },
        { url: "/icon-192.png", sizes: "192x192", type: "image/png" },
      ],
      apple: [{ url: "/apple-touch-icon.png", sizes: "180x180" }],
    },
    manifest: "/site.webmanifest",
    openGraph: {
      title: "Липецкий котёл",
      description: "Новости и аналитика Липецка и области — без лишнего шума",
      type: "website",
      locale: "ru_RU",
      siteName: "Липецкий котёл",
      images: [{ url: `${origin}/og-v4.jpg`, width: 1200, height: 630, alt: "Липецкий котёл — новости Липецка и области" }],
    },
    twitter: {
      card: "summary_large_image",
      title: "Липецкий котёл",
      description: "Новости и аналитика Липецка и области — без лишнего шума",
      images: [`${origin}/og-v4.jpg`],
    },
  };
}

export const viewport: Viewport = {
  themeColor: "#0e1422",
  width: "device-width",
  initialScale: 1,
};

// Правила для браузера (только статичная копия): скрипты и запросы — только со своего сайта, окна — только плееры
// YouTube, VK Видео и Rutube. Даже если в страницу попадёт чужой код, подгрузить скрипт со стороны он не сможет.
const STATIC_CSP = [
  "default-src 'self'",
  "script-src 'self' 'unsafe-inline'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: https:",
  "media-src 'self' https:",
  "font-src 'self' data:",
  "connect-src 'self'",
  "frame-src https://www.youtube-nocookie.com https://www.youtube.com https://vkvideo.ru https://*.vkvideo.ru https://vk.com https://vk.ru https://rutube.ru",
  "object-src 'none'",
  "base-uri 'none'",
  "form-action 'self'",
].join("; ");

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="ru">
      {STATIC_FEED?.static && (
        <head>
          <meta httpEquiv="Content-Security-Policy" content={STATIC_CSP} />
        </head>
      )}
      <body>{children}</body>
    </html>
  );
}
