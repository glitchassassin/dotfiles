# Home Manager additions for the MacBook (standalone Home Manager).
# Mac-only shell setup (Android SDK, Java, colima, etc.) lives in the
# untracked ~/.zshrc.local instead, so it doesn't leak into the devbox.
{ ... }:
{
  home.username = "jon";
  home.homeDirectory = "/Users/jon";
}
