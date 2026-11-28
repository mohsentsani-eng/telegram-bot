"""Print the numeric ID of the dedicated test account without exposing the bot token."""
import asyncio
from getpass import getpass
import secrets

from aiogram import Bot

from tools.apex_staging import verify_bot_identity


async def find_test_account():
    name = input("Public staging bot username: ").strip().lstrip("@")
    token = getpass("Staging bot token (hidden): ").strip()
    try:
        async with Bot(token) as bot:
            verify_bot_identity(await bot.get_me(), name)
            command = f"/start apex_id_{secrets.token_hex(8)}"
            print(f"Send this exact message in a private chat with @{name}: {command}")
            print("Use only the dedicated Telegram test account.")
            input("After sending it, press Enter here. ")
            updates = await bot.get_updates(limit=100, allowed_updates=["message"])
            senders = {
                message.from_user.id
                for update in updates
                if (message := update.message) is not None
                and message.chat.type == "private"
                and message.text == command
                and message.from_user is not None
                and not message.from_user.is_bot
            }
    except Exception as error:
        raise SystemExit(f"Telegram check failed: {type(error).__name__}") from None
    if len(senders) != 1:
        raise SystemExit("The command was not matched to one account. Run again with a new command.")
    print(f"APEX_STAGING_TELEGRAM_ID={senders.pop()}")


if __name__ == "__main__":
    asyncio.run(find_test_account())
