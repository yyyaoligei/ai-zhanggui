from decimal import Decimal

from app.pricing import apply_formula, line_amount


def test_mul_rounds_up_and_down():
    # 成本 18.30 元 ×1.2 = 21.96 元
    assert apply_formula("mul", Decimal("1.2"), "up", Decimal(1830)) == 2200
    assert apply_formula("mul", Decimal("1.2"), "down", Decimal(1830)) == 2100


def test_add_and_fixed():
    assert apply_formula("add", Decimal("10"), "up", Decimal(2000)) == 3000
    assert apply_formula("fixed", Decimal("85"), "up", None) == 8500


def test_no_cost_or_no_rule():
    assert apply_formula("mul", Decimal("1.2"), "up", None) is None
    assert apply_formula("none", None, "up", Decimal(100)) is None


def test_exact_yuan_not_bumped():
    assert apply_formula("mul", Decimal("1.5"), "up", Decimal(2000)) == 3000


def test_line_amount_rounding():
    # 菜小秘小票：1.5 包 × 5 元 = 7.5 → 8
    assert line_amount(Decimal("1.5"), 500) == 800
    assert line_amount(Decimal("1.5"), 500, "fen") == 750
    assert line_amount(Decimal("2.333"), 300, "fen") == 700
