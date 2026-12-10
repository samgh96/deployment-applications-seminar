// Helpers for pulling typed values out of request/socket params.

import { DomainError } from "./errors.js";

export function integer(params, key, fallback) {
  const value = params?.[key];
  return value === undefined || value === null ? fallback : castInteger(value, key);
}

export function requiredInteger(params, key) {
  const value = params?.[key];
  if (value === undefined || value === null) throw new DomainError("missing_param", key);
  return castInteger(value, key);
}

export function requiredString(params, key) {
  const value = params?.[key];
  if (value === undefined || value === null) throw new DomainError("missing_param", key);
  if (typeof value !== "string") throw new DomainError("bad_param", key);
  return value;
}

// Accepts JSON integers and integer strings ("42", "-7"). Out-of-range values
// pass through so the board can reject them with invalid_score.
function castInteger(value, key) {
  if (typeof value === "number" && Number.isInteger(value)) return value;
  if (typeof value === "string" && /^[+-]?\d+$/.test(value)) return Number(value);
  throw new DomainError("bad_param", key);
}
