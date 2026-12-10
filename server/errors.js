// Domain errors and how they map to HTTP statuses and human-readable messages.

export class DomainError extends Error {
  constructor(code, detail) {
    super(detail ? `${code}: ${detail}` : code);
    this.code = code;
    this.detail = detail;
  }
}

const NAME_RULE = "must be 1-64 characters of letters, digits, _ - .";

export function describe(err) {
  switch (err?.code) {
    case "not_found":
      return [404, "not found"];
    case "invalid_board":
      return [422, `board name ${NAME_RULE}`];
    case "invalid_player":
      return [422, `player name ${NAME_RULE}`];
    case "invalid_score":
      return [422, "score must be an integer between -2^53 and 2^53"];
    case "missing_param":
      return [400, `missing parameter: ${err.detail}`];
    case "bad_param":
      return [400, `invalid parameter: ${err.detail}`];
    case "redis":
      return [503, "storage unavailable"];
    default:
      return [500, "internal error"];
  }
}

export const message = (err) => describe(err)[1];
