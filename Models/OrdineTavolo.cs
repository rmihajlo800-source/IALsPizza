namespace IALsPizza.Models;

// Una riga piatta del risultato SQL (un prodotto di un ordine)
public record RigaOrdineDb(
    int IdOrdine,
    string Stato,
    int Quantita,
    string Prodotto,
    string? Personalizzazioni,
    decimal TotaleRiga);

// Un ordine del tavolo, con le righe già formattate e il totale
public record OrdineTavolo(
    int Numero,
    string Stato,
    IReadOnlyList<string> Righe,
    decimal Totale);