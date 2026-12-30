"use client";

import { useRouter } from "next/navigation";
import { useEffect } from "react";
import { SplashScreen } from "@/components/layout/splash-screen";
import { SessionCheck } from "@/features/auth/components/session-check";
import { useAuthStore } from "@/features/auth/store";
import { usePreferencesStore } from "@/features/preferences";

export default function Home() {
  const router = useRouter();
  const isAuthenticated = useAuthStore((state) => state.isAuthenticated);
  const isInitialized = useAuthStore((state) => state.isInitialized);
  const defaultLandingPage = usePreferencesStore(
    (state) => state.notes.defaultLandingPage,
  );

  useEffect(() => {
    if (!isInitialized) return;

    if (isAuthenticated) {
      router.replace(
        defaultLandingPage === "tagless" ? "/notes?tagless=1" : "/notes",
      );
    } else {
      router.replace("/login");
    }
  }, [isInitialized, isAuthenticated, defaultLandingPage, router]);

  return (
    <SessionCheck>
      <SplashScreen checking={false} />
    </SessionCheck>
  );
}
