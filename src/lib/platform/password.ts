export const passwordHint = "Usá al menos 8 caracteres, una mayúscula y un carácter especial (por ejemplo, !).";

export function validNewPassword(value: string): boolean {
    return Array.from(value).length >= 8 && /\p{Lu}/u.test(value) && /[\p{P}\p{S}]/u.test(value);
}
