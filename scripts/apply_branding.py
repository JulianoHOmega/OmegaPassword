"""Instala a identidade nativa depois de gerar as plataformas com Flutter."""
from pathlib import Path
import re
import shutil

root = Path(__file__).resolve().parents[1]
source = root / "assets" / "branding"

def rewrite(path, transform):
    text = path.read_text(encoding="utf-8")
    updated = transform(text)
    if updated != text:
        path.write_text(updated, encoding="utf-8")

# Windows: recurso ICO com várias resoluções, exe e metadados.
windows = root / "windows"
if windows.exists():
    icon = windows / "runner" / "resources" / "app_icon.ico"
    shutil.copyfile(source / "omega_icon.ico", icon)
    rewrite(windows / "CMakeLists.txt",
            lambda text: re.sub(r'set\(BINARY_NAME\s+[^)]+\)', 'set(BINARY_NAME "OmegaPassword")', text))
    rewrite(windows / "runner" / "main.cpp",
            lambda text: text.replace('L"omega_password"', 'L"OmegaPassword"'))
    rewrite(windows / "runner" / "Runner.rc",
            lambda text: text.replace('"omega_password', '"OmegaPassword')
                             .replace('"br.com.omegasoftwarebr"', '"OmegaSoftwareBr"'))
    assert "app_icon.ico" in (windows / "runner" / "Runner.rc").read_text(encoding="utf-8")
    print("Windows: recurso EXE/barra de tarefas atualizado.")

# Linux: título e nome do executável. O ícone do aplicativo é carregado a
# partir do asset Flutter embutido no bundle (independente do diretório atual).
linux = root / "linux"
if linux.exists():
    rewrite(linux / "CMakeLists.txt",
            lambda text: re.sub(r'set\(BINARY_NAME\s+[^)]+\)', 'set(BINARY_NAME "OmegaPassword")', text))
    marker = "  // OmegaPassword: portable window icon."
    code = """
  // OmegaPassword: portable window icon.
  g_autofree gchar* binary_path = g_file_read_link("/proc/self/exe", nullptr);
  if (binary_path != nullptr) {
    g_autofree gchar* binary_dir = g_path_get_dirname(binary_path);
    g_autofree gchar* icon_path = g_build_filename(
        binary_dir, "data", "flutter_assets", "assets", "branding",
        "omega_icon.png", nullptr);
    gtk_window_set_icon_from_file(window, icon_path, nullptr);
  }
"""
    def linux_runner(text):
        text = text.replace('"omega_password"', '"OmegaPassword"')
        if marker not in text:
            anchor = "  // Use a header bar"
            if anchor not in text:
                raise RuntimeError("Template Linux inesperado; não foi possível instalar o ícone.")
            text = text.replace(anchor, code + "\n" + anchor, 1)
        return text
    rewrite(linux / "runner" / "my_application.cc", linux_runner)
    print("Linux: título e ícone da janela atualizados.")

# Android: nome exibido, ícones por densidade da tela e launcher.
android = root / "android"
if android.exists():
    res = android / "app" / "src" / "main" / "res"
    for density in ["mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"]:
        relative = Path(f"mipmap-{density}") / "ic_launcher.png"
        (res / relative).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / "android" / relative, res / relative)
    manifest = android / "app" / "src" / "main" / "AndroidManifest.xml"
    rewrite(manifest, lambda text: text.replace('android:label="omega_password"', 'android:label="OmegaPassword"'))
    print("Android: ícones e nome do launcher atualizados.")

if not any(path.exists() for path in (windows, linux, android)):
    raise RuntimeError("Execute flutter create antes de aplicar os ícones.")
