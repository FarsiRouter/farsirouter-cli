# FarsiRouter CLI

یک دستور، یک ایجنت برنامه‌نویسی در ترمینال — مستقیم وصل به [فارسی‌روتر](https://farsirouter.ir).

```bash
curl -fsSL https://farsirouter.ir/install | bash
```

بعد یک ترمینال تازه باز کنید و داخل پوشهٔ پروژه بزنید:

```bash
farsirouter
```

## چطور کار می‌کند؟

این ریپو فقط **یک اسکریپت نصب** (`install.sh`) است؛ نه فورک و نه محصول جدید.

- نسخهٔ رسمی **[Kilo CLI](https://github.com/Kilo-Org/kilocode)** را (متن‌باز، مجوز MIT) دانلود و در `~/.farsirouter/kilo` نصب می‌کند. نسخه و SHA-256 فایل‌ها داخل اسکریپت ثابت شده، پس فایل دستکاری‌شده نصب نمی‌شود.
- یک اسکریپت کوچک به نام `farsirouter` می‌سازد که Kilo را طوری اجرا می‌کند که فارسی‌روتر تنها ارائه‌دهندهٔ مدل باشد. لیست مدل‌ها (فقط مدل‌هایی که قابلیت Tools دارند) هنگام نصب از `GET /v1/cli/kilo` دانلود می‌شود و روزی یک بار به‌روز می‌شود.
- صفحهٔ اول ایجنت را برند می‌کند: به‌جای لوگوی «kilo»، حروف «FARSIROUTER» نمایش داده می‌شود و زیرش «Powered by Kilo Code» (با یک پلاگین رسمی TUI، بدون دست‌زدن به باینری).
- کلید API شما در `~/.farsirouter/api_key` با دسترسی `600` ذخیره می‌شود.
- تله‌متری و آپدیت خودکار Kilo خاموش می‌شود.

هیچ فایلی بیرون از `~/.farsirouter` دست نمی‌خورد، به‌جز یک خط `PATH` در فایل پروفایل شل.

## دستورها

| دستور | کار |
| --- | --- |
| `farsirouter` | باز کردن ایجنت در پوشهٔ فعلی |
| `farsirouter run "..."` | اجرای یک‌بارهٔ یک دستور |
| `farsirouter login` | ذخیره یا عوض کردن کلید API |
| `farsirouter logout` | پاک کردن کلید ذخیره‌شده |
| `farsirouter refresh` | به‌روز کردن لیست مدل‌ها |
| `farsirouter update` | به‌روزرسانی (همین نصب‌کننده را دوباره اجرا می‌کند) |
| `farsirouter uninstall` | حذف کامل |

بقیهٔ آرگومان‌ها مستقیم به Kilo CLI می‌رسند؛ `farsirouter --help` را ببینید.

## نیازمندی‌ها

- macOS یا Linux (x64 یا arm64) — ویندوز از داخل WSL
- `curl` و برای macOS `unzip` (از قبل نصب‌اند)

## تنظیمات (متغیرهای محیطی)

| متغیر | توضیح |
| --- | --- |
| `FARSIROUTER_API_KEY` | کلید را بدون پرسیدن بدهید (مثلاً در CI) |
| `FARSIROUTER_HOME` | پوشهٔ نصب (پیش‌فرض `~/.farsirouter`) |
| `FARSIROUTER_MIRROR` | آدرس جایگزین فایل‌های Kilo برای وقتی GitHub در دسترس نیست |
| `FARSIROUTER_NO_MODIFY_PATH=1` | فایل پروفایل شل را تغییر نده |
| `FARSIROUTER_KILO_VERSION` | نصب نسخهٔ خاصی از Kilo |

### اگر GitHub در دسترس نیست

فایل `kilo-<platform>.zip` یا `.tar.gz` را از [صفحهٔ انتشار](https://github.com/Kilo-Org/kilocode/releases/tag/v7.8.40) بگیرید، جای دیگری بگذارید (سرور خودتان یا حتی یک پوشهٔ محلی) و به این شکل نصب کنید:

```bash
curl -fsSL https://farsirouter.ir/install | FARSIROUTER_MIRROR="file://$HOME/Downloads/kilo" bash
```

ساختار موردنیاز: `<mirror>/v7.8.40/kilo-<target>.<ext>`

## برای ادمین‌های فارسی‌روتر (خودمیزبان)

اسکریپت به این آدرس‌ها وصل می‌شود؛ همه قابل تغییر با متغیرهای محیطی:

- `FARSIROUTER_SITE` (پیش‌فرض `https://farsirouter.ir`) — اسکریپت نصب و `update`
- `FARSIROUTER_API_BASE` (پیش‌فرض `https://api.farsirouter.ir/v1`) — `GET <base>/cli/kilo` (لیست مدل‌ها به شکل تنظیمات آمادهٔ Kilo) و API چت

پس برای نصب روی سرور خودتان فقط همین دو متغیر را عوض کنید:

```bash
curl -fsSL https://raw.githubusercontent.com/FarsiRouter/farsirouter-cli/main/install.sh \
  | FARSIROUTER_SITE=https://your-site.example FARSIROUTER_API_BASE=https://api.your-site.example/v1 bash
```

## مجوز

[MIT](LICENSE) — اسکریپت نصب این ریپو.

**Kilo CLI** محصول [Kilo Code](https://github.com/Kilo-Org/kilocode) است (مجوز MIT) و نام و نشان آن متعلق به صاحبانش است. این ریپو فقط از نصب رسمی آن استفاده می‌کند؛ هیچ وابستگی رسمی یا تأییدشده‌ای با آن ندارد. سهم کد OpenCode (پایهٔ Kilo CLI) متعلق به سازندگان آن است.
