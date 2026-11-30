"""Core data model (Report §3.3 Abstraction): every input becomes one Transaction."""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import date
from enum import Enum

CATEGORIES = ["Food", "Transport", "Education", "Entertainment", "Shopping", "Other"]
FOOD_SUBCATEGORIES = ["Meals", "Coffee", "Delivery"]


class TxType(str, Enum):
    INCOME = "Income"
    EXPENSE = "Expense"
    TRANSFER = "Transfer"
    UNKNOWN = "Unknown"


class TxStatus(str, Enum):
    CONFIRMED = "Confirmed"
    EXCLUDED = "Excluded"
    NEEDS_CLARIFICATION = "NeedsClarification"


class Source(str, Enum):
    VOICE = "Voice"
    MANUAL = "Manual entry"
    BANK = "Bank message"
    RECEIPT = "Receipt"
    SCREENSHOT = "Screenshot"
    PLATFORM = "Platform text"


class BudgetLevel(str, Enum):
    OK = "OK"
    WARNING = "Warning"
    OVER = "Over budget"


@dataclass
class Draft:
    """Output of a reader (stage A2): fields extracted from one raw item, not yet cleaned."""

    source: Source
    raw: str
    amount: int | None = None  # VND, signed: + income candidate, - expense candidate
    date: date | None = None
    description: str = ""
    account: str | None = None


@dataclass
class Transaction:
    id: str
    date: date
    amount: int  # positive VND
    type: TxType
    merchant: str
    description: str = ""
    account: str | None = None
    category: str | None = None
    subcategory: str | None = None
    sources: list[Source] = field(default_factory=list)
    status: TxStatus = TxStatus.CONFIRMED


@dataclass
class Question:
    """A clarification/notice for the user (stage D2). The system never guesses silently."""

    # duplicate | transfer | ambiguous | unreadable | missing_field | unknown_category | routed
    kind: str
    message: str
    transaction_id: str | None = None


@dataclass
class Preferences:
    savings_goal: int
    priority: dict[str, str]  # "Food/Coffee" -> "Low" | "Essential"
    own_accounts: list[dict]


@dataclass
class CategoryStatus:
    category: str
    spent: int
    limit: int
    percent: float
    level: BudgetLevel
    # C3 pace check (P12): what a steady pace would have spent by today, and whether the
    # category is ahead of it while still under the 80% warning line.
    expected_by_today: int | None = None
    ahead_of_pace: bool = False


@dataclass
class MonthlySummary:
    total_income: int
    total_expenses: int
    remaining: int
    savings_goal: int

    @property
    def goal_achieved(self) -> bool:
        return self.remaining >= self.savings_goal
