namespace IALsPizza.Models;

public record PersonalizzazioneBozza(int IdIngrediente, string Nome, string Tipo, decimal Importo);

public class RigaBozza
{
    public Guid Id { get; } = Guid.NewGuid();
    public required int IdProdotto { get; init; }
    public required string Nome { get; init; }
    public required decimal PrezzoUnitario { get; init; }
    public int Quantita { get; set; } = 1;
    public List<PersonalizzazioneBozza> Personalizzazioni { get; init; } = [];

    public decimal Totale => (PrezzoUnitario + Personalizzazioni.Sum(p => p.Importo)) * Quantita;

    // Come nella coda della cucina: prima le rimozioni, poi le aggiunte
    public string? TestoPersonalizzazioni => Personalizzazioni.Count == 0
        ? null
        : string.Join(", ", Personalizzazioni
            .OrderBy(p => p.Tipo == "rimozione" ? 0 : 1)
            .Select(p => $"{(p.Tipo == "rimozione" ? "−" : "+")} {p.Nome.ToLowerInvariant()}"));
}